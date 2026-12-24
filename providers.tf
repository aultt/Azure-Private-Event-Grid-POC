# A null subscription falls back to ARM_SUBSCRIPTION_ID.
provider "azurerm" {
  subscription_id = var.subscription_id

  features {
    key_vault {
      # The vault has purge protection (required for customer-managed keys), so
      # neither it nor its key can be purged during the soft-delete window.
      purge_soft_delete_on_destroy       = false
      purge_soft_deleted_keys_on_destroy = false
      recover_soft_deleted_key_vaults    = true
    }
  }

  # Register the resource providers listed in DEPLOYMENT.md yourself.
  resource_provider_registrations = "none"
}

provider "azapi" {
  subscription_id = var.subscription_id
}
