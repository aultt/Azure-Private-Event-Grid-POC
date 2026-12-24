output "resource_group_name" {
  description = "Resource group holding the PoC"
  value       = azurerm_resource_group.this.name
}

output "key_vault_name" {
  description = "Key Vault name"
  value       = azurerm_key_vault.this.name
}

output "key_id" {
  description = "Versionless ID of the key created for the topic"
  value       = azurerm_key_vault_key.topic.versionless_id
}

output "topic_id" {
  description = "Event Grid topic resource ID"
  value       = azapi_resource.topic.id
}

output "topic_endpoint" {
  description = "Publishing endpoint, reachable only through the private endpoint"
  value       = try(azapi_resource.topic.output.properties.endpoint, null)
}

output "cmk_enabled" {
  description = "Whether the topic is configured to use the customer-managed key"
  value       = var.enable_cmk
}

output "private_endpoint_ips" {
  description = "Private IP addresses of the two endpoints"
  value = {
    key_vault = module.keyvault_private_endpoint.private_ip_address
    topic     = module.topic_private_endpoint.private_ip_address
  }
}
