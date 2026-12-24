variable "subscription_id" {
  description = "Subscription for the PoC. It must also hold the hub. Null falls back to ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "location" {
  description = "Azure region for the Key Vault, identity and topic. May differ from the hub's region; the private endpoints always follow the hub VNet."
  type        = string
  default     = "eastus2"
}

variable "name_prefix" {
  description = "Prefix used in resource names."
  type        = string
  default     = "egcmk"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,11}$", var.name_prefix))
    error_message = "name_prefix must be 2-12 lowercase letters or digits, starting with a letter (Key Vault names are limited to 24 characters)."
  }
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    environment = "poc"
    workload    = "private-event-grid"
  }
}

# ── Existing hub ─────────────────────────────────────────────────────────────

variable "hub_resource_group_name" {
  description = "Resource group holding the hub VNet and its privatelink.vaultcore.azure.net private DNS zone"
  type        = string
}

variable "hub_vnet_name" {
  description = "Existing hub VNet that hosts the private endpoints"
  type        = string
}

variable "hub_privatelink_subnet_name" {
  description = "Existing hub subnet for the private endpoints. The machine running OpenTofu must be able to reach it."
  type        = string
  default     = "snet-privatelink"
}

variable "create_eventgrid_dns_zone" {
  description = "Create privatelink.eventgrid.azure.net and link it to the hub VNet. Set false if the hub resource group already holds that zone, because a VNet can link to only one zone of a given name."
  type        = bool
  default     = true
}

variable "keyvault_private_ip" {
  description = "Optional static IP for the Key Vault private endpoint, free in the hub subnet. Null = dynamic."
  type        = string
  default     = null
}

# ── Event Grid ───────────────────────────────────────────────────────────────

variable "enable_cmk" {
  description = "Encrypt the topic with the customer-managed key. Needs the subscription feature Microsoft.EventGrid/CustomerManagedKeyFeature to be Registered. While false, the topic uses Microsoft-managed keys."
  type        = bool
  default     = false
}

variable "enable_access_keys" {
  description = "Allow publishing with the topic's access keys and SAS tokens. False accepts only Microsoft Entra ID tokens."
  type        = bool
  default     = false
}
