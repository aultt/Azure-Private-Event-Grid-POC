resource "azurerm_key_vault" "this" {
  name                       = local.key_vault_name
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = true # required for customer-managed keys

  # Access policies, so the deploying identity needs no role assignment rights.
  rbac_authorization_enabled = false

  public_network_access_enabled = false
  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = var.tags
}

# The identity running OpenTofu: manage the key.
resource "azurerm_key_vault_access_policy" "deployer" {
  key_vault_id = azurerm_key_vault.this.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  key_permissions = [
    "Create", "Delete", "Get", "GetRotationPolicy", "List", "Recover",
    "SetRotationPolicy", "Update",
  ]
}

# The topic's identity: only what encryption needs.
resource "azurerm_key_vault_access_policy" "topic" {
  key_vault_id = azurerm_key_vault.this.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = azurerm_user_assigned_identity.topic.principal_id

  key_permissions = ["Get", "UnwrapKey", "WrapKey"]
}

# Creating or reading a key is a data-plane call through the private endpoint.
# Give its DNS record time to appear first.
resource "time_sleep" "keyvault_dns" {
  create_duration = "60s"

  depends_on = [module.keyvault_private_endpoint]
}

resource "azurerm_key_vault_key" "topic" {
  name         = "eventgrid-cmk"
  key_vault_id = azurerm_key_vault.this.id
  key_type     = "RSA"
  key_size     = 2048
  key_opts     = ["unwrapKey", "wrapKey"]
  tags         = var.tags

  depends_on = [
    azurerm_key_vault_access_policy.deployer,
    time_sleep.keyvault_dns,
  ]
}
