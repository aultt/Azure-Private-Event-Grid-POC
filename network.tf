# ── Existing hub ─────────────────────────────────────────────────────────────

data "azurerm_virtual_network" "hub" {
  name                = var.hub_vnet_name
  resource_group_name = var.hub_resource_group_name
}

data "azurerm_subnet" "privatelink" {
  name                 = var.hub_privatelink_subnet_name
  virtual_network_name = var.hub_vnet_name
  resource_group_name  = var.hub_resource_group_name
}

# Owned by the hub, so destroying this stack cannot break other vaults' DNS.
data "azurerm_private_dns_zone" "keyvault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.hub_resource_group_name
}

# ── Event Grid private DNS ───────────────────────────────────────────────────

data "azurerm_private_dns_zone" "eventgrid" {
  count = var.create_eventgrid_dns_zone ? 0 : 1

  name                = "privatelink.eventgrid.azure.net"
  resource_group_name = var.hub_resource_group_name
}

resource "azurerm_private_dns_zone" "eventgrid" {
  count = var.create_eventgrid_dns_zone ? 1 : 0

  name                = "privatelink.eventgrid.azure.net"
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "eventgrid" {
  count = var.create_eventgrid_dns_zone ? 1 : 0

  name                  = "link-hub"
  resource_group_name   = azurerm_resource_group.this.name
  private_dns_zone_name = azurerm_private_dns_zone.eventgrid[0].name
  virtual_network_id    = data.azurerm_virtual_network.hub.id
  registration_enabled  = false
  tags                  = var.tags
}

locals {
  eventgrid_dns_zone_id = var.create_eventgrid_dns_zone ? azurerm_private_dns_zone.eventgrid[0].id : data.azurerm_private_dns_zone.eventgrid[0].id
}

# ── Private endpoints ────────────────────────────────────────────────────────

# A private endpoint must be in the same region as its VNet, not its target.
module "keyvault_private_endpoint" {
  source = "./modules/private-endpoint"

  name                  = "pe-${local.key_vault_name}"
  location              = data.azurerm_virtual_network.hub.location
  resource_group_name   = azurerm_resource_group.this.name
  subnet_id             = data.azurerm_subnet.privatelink.id
  target_resource_id    = azurerm_key_vault.this.id
  subresource_name      = "vault"
  private_ip_address    = var.keyvault_private_ip
  ip_config_member_name = "default"
  private_dns_zone_ids  = [data.azurerm_private_dns_zone.keyvault.id]
  tags                  = var.tags
}

module "topic_private_endpoint" {
  source = "./modules/private-endpoint"

  name                 = "pe-${local.topic_name}"
  location             = data.azurerm_virtual_network.hub.location
  resource_group_name  = azurerm_resource_group.this.name
  subnet_id            = data.azurerm_subnet.privatelink.id
  target_resource_id   = azapi_resource.topic.id
  subresource_name     = "topic"
  private_dns_zone_ids = [local.eventgrid_dns_zone_id]
  tags                 = var.tags
}
