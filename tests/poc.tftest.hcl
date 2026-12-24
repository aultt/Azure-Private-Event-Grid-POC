# Offline: every provider is mocked, so no credentials or Azure calls are needed.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-4000-8000-000000000001"
      object_id = "00000000-0000-4000-8000-000000000002"
    }
  }
  mock_data "azurerm_virtual_network" {
    defaults = {
      id       = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub"
      location = "centralus"
    }
  }
  mock_data "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-hub/providers/Microsoft.Network/virtualNetworks/vnet-hub/subnets/snet-privatelink"
    }
  }
  mock_data "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-hub/providers/Microsoft.Network/privateDnsZones/hub-owned"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.Network/privateDnsZones/created-here"
    }
  }
  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example"
    }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/example"
      principal_id = "00000000-0000-4000-8000-000000000004"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.KeyVault/vaults/example"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = {
      id             = "https://example.vault.azure.net/keys/example/00000000000000000000000000000000"
      versionless_id = "https://example.vault.azure.net/keys/example"
    }
  }
}

mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-4000-8000-000000000003/resourceGroups/rg-example/providers/Microsoft.EventGrid/topics/example"
    }
  }
}
mock_provider "random" {
  mock_resource "random_id" {
    defaults = { hex = "a1b2c3" }
  }
}
mock_provider "time" {}

variables {
  hub_resource_group_name = "rg-hub"
  hub_vnet_name           = "vnet-hub"
}

run "defaults_are_private" {
  command = apply

  assert {
    condition     = !azurerm_key_vault.this.public_network_access_enabled && azurerm_key_vault.this.purge_protection_enabled
    error_message = "The Key Vault must be private and purge-protected."
  }
  assert {
    condition     = azapi_resource.topic.body.properties.publicNetworkAccess == "Disabled" && azapi_resource.topic.body.properties.disableLocalAuth
    error_message = "The topic must be private and accept only Entra ID by default."
  }
  assert {
    condition     = !output.cmk_enabled && !can(azapi_resource.topic.body.properties.encryption)
    error_message = "The encryption block must be absent until enable_cmk is set."
  }
  assert {
    condition     = local.eventgrid_dns_zone_id == azurerm_private_dns_zone.eventgrid[0].id && length(azurerm_private_dns_zone_virtual_network_link.eventgrid) == 1
    error_message = "By default the stack creates and links the Event Grid zone."
  }
}

run "endpoints_follow_the_hub_region" {
  command = plan
  variables { location = "eastus2" }

  assert {
    condition     = azurerm_key_vault.this.location == "eastus2" && data.azurerm_virtual_network.hub.location == "centralus"
    error_message = "The test needs different regions for the hub and the PoC."
  }
  assert {
    condition     = module.keyvault_private_endpoint.location == "centralus" && module.topic_private_endpoint.location == "centralus"
    error_message = "Private endpoints must be in the hub VNet's region."
  }
}

run "cmk_enabled" {
  command = apply
  variables { enable_cmk = true }

  assert {
    condition     = azapi_resource.topic.body.properties.encryption.customerManagedKeyEncryption[0].keyEncryptionKeyUrl == azurerm_key_vault_key.topic.versionless_id
    error_message = "The topic must use the versionless key ID."
  }
  assert {
    condition     = azapi_resource.topic.body.properties.encryption.customerManagedKeyEncryption[0].keyEncryptionKeyIdentity.userAssignedIdentityResourceId == azurerm_user_assigned_identity.topic.id
    error_message = "The topic must reach the key with its user-assigned identity."
  }
}

run "existing_eventgrid_zone" {
  command = apply
  variables { create_eventgrid_dns_zone = false }

  assert {
    condition     = length(azurerm_private_dns_zone.eventgrid) == 0 && length(azurerm_private_dns_zone_virtual_network_link.eventgrid) == 0 && local.eventgrid_dns_zone_id == data.azurerm_private_dns_zone.eventgrid[0].id
    error_message = "The hub's zone must be used, not created."
  }
}

run "access_keys_opt_in" {
  command = plan
  variables { enable_access_keys = true }

  assert {
    condition     = !azapi_resource.topic.body.properties.disableLocalAuth
    error_message = "enable_access_keys should turn local authentication on."
  }
}

run "longest_prefix_fits" {
  command = apply
  variables { name_prefix = "abcdefghijkl" }

  assert {
    condition     = length(azurerm_key_vault.this.name) <= 24
    error_message = "Key Vault names are limited to 24 characters."
  }
}

run "rejects_long_name_prefix" {
  command = plan
  variables { name_prefix = "abcdefghijklm" }
  expect_failures = [var.name_prefix]
}
