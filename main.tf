# Private Event Grid custom topic with an optional customer-managed key (CMK).
# See DEPLOYMENT.md for prerequisites and for what has and has not been tested.

data "azurerm_client_config" "current" {}

# Key Vault names are global, topic names are unique per region, and a
# soft-deleted vault keeps its name reserved.
resource "random_id" "suffix" {
  byte_length = 3
}

locals {
  suffix              = random_id.suffix.hex
  resource_group_name = "rg-${var.name_prefix}-${local.suffix}"
  key_vault_name      = "kv-${var.name_prefix}-${local.suffix}"
  identity_name       = "id-${var.name_prefix}-${local.suffix}"
  topic_name          = "egt-${var.name_prefix}-${local.suffix}"
}

resource "azurerm_resource_group" "this" {
  name     = local.resource_group_name
  location = var.location
  tags     = var.tags
}

# User-assigned, so it can be granted access to the key before the topic exists.
resource "azurerm_user_assigned_identity" "topic" {
  name                = local.identity_name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags
}

# ── Event Grid topic ─────────────────────────────────────────────────────────

# azapi, because azurerm_eventgrid_topic has no encryption block. Customer-managed
# keys need this preview API version: 2025-02-15 rejects them.
resource "azapi_resource" "topic" {
  type      = "Microsoft.EventGrid/topics@2025-07-15-preview"
  name      = local.topic_name
  parent_id = azurerm_resource_group.this.id
  location  = azurerm_resource_group.this.location
  tags      = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.topic.id]
  }

  body = {
    properties = merge(
      {
        inputSchema         = "EventGridSchema"
        publicNetworkAccess = "Disabled"
        disableLocalAuth    = !var.enable_access_keys
      },
      var.enable_cmk ? {
        encryption = {
          customerManagedKeyEncryption = [
            {
              keyEncryptionKeyIdentity = {
                type                           = "UserAssigned"
                userAssignedIdentityResourceId = azurerm_user_assigned_identity.topic.id
              }
              # Versionless, so Event Grid follows key rotation.
              keyEncryptionKeyUrl = azurerm_key_vault_key.topic.versionless_id
            }
          ]
        }
      } : {}
    )
  }

  response_export_values = ["properties.endpoint"]

  # The identity needs its key permissions before the key is bound.
  depends_on = [azurerm_key_vault_access_policy.topic]
}
