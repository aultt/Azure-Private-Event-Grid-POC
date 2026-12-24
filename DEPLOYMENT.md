# Deployment guide and lessons learned

## Prerequisites

1. OpenTofu 1.9+ or Terraform 1.9+, and the Azure CLI signed in.
2. A hub in the same subscription, in any region, with:
   - a VNet with a subnet for private endpoints (`hub_privatelink_subnet_name`);
   - a `privatelink.vaultcore.azure.net` private DNS zone in the same resource
     group as the VNet, linked to that VNet.

   If the VNet is already linked to a `privatelink.eventgrid.azure.net` zone, set
   `create_eventgrid_dns_zone = false`. That zone must be in the same resource group.
3. A machine that reaches the hub's private endpoints **and** resolves both
   `privatelink` zones to them: a VM or runner in the hub, or an on-premises
   machine over VPN/ExpressRoute that forwards the zones to a DNS resolver in the
   hub. Without this, creating the key fails with `403 ForbiddenByConnection`.
4. These resource providers registered: `Microsoft.EventGrid`,
   `Microsoft.KeyVault`, `Microsoft.ManagedIdentity`, `Microsoft.Network`.
5. Permissions: create resources in the subscription, join the hub subnet, link a
   private DNS zone to the hub VNet, and write records in the hub's DNS zone. For
   example Contributor on the subscription.

## Deploy

```sh
export ARM_SUBSCRIPTION_ID="<your-subscription-id>"
cp terraform.tfvars.example terraform.tfvars   # set the hub names
tofu init
tofu plan
tofu apply
```

The topic is now private and encrypted with Microsoft-managed keys. The vault, key
and identity exist but the topic does not use the key yet.

## Enable the customer-managed key

Register the feature early. It can stay `Pending` for a long time and may need
Microsoft's approval:

```sh
az feature register --namespace Microsoft.EventGrid --name CustomerManagedKeyFeature
az feature show --namespace Microsoft.EventGrid --name CustomerManagedKeyFeature \
  --query properties.state -o tsv
```

Once it shows `Registered`:

```sh
az provider register --namespace Microsoft.EventGrid
```

Then set `enable_cmk = true` and apply. The plan should show an in-place update of
the topic. If it shows a replacement, stop: that is not expected.

⚠️ This step has not been tested on Azure. In particular, the vault has no public
access and relies on `bypass = "AzureServices"`. Microsoft's
[list of trusted services](https://learn.microsoft.com/azure/key-vault/general/overview-vnet-service-endpoints#trusted-services)
mentions Event Grid only for namespace custom-domain certificates, not for topic
encryption. If Event Grid cannot reach the key, that is the first thing to check.

## Verify

```sh
KV=$(tofu output -raw key_vault_name)
TOPIC_ID=$(tofu output -raw topic_id)

az keyvault show -n "$KV" --query properties.publicNetworkAccess -o tsv   # Disabled
az resource show --ids "$TOPIC_ID" --api-version 2025-07-15-preview \
  --query "{public:properties.publicNetworkAccess, encryption:properties.encryption}"
nslookup "$KV.vault.azure.net"   # a private address, through privatelink
```

With CMK on, `encryption` shows the key URL and the identity.

To publish, give the publisher the **EventGrid Data Sender** role on the topic and
send from a machine with private access:

```sh
TOKEN=$(az account get-access-token --resource https://eventgrid.azure.net --query accessToken -o tsv)
curl -i "$(tofu output -raw topic_endpoint)?api-version=2018-01-01" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '[{"id":"1","eventType":"poc.test","subject":"poc","eventTime":"2026-01-01T00:00:00Z","dataVersion":"1.0","data":{}}]'
```

## Lessons learned

| Symptom | Cause | Fix |
|---------|-------|-----|
| `409 ResourceConflict`, CMK not supported with the API version | `2025-02-15` rejects the key at run time | Use `2025-07-15-preview` |
| `409 ResourceConflict`, CMK feature not enabled in the region | Subscription feature not registered | Register it, or deploy with `enable_cmk = false` first |
| `properties.encryption` is not expected here | The `azapi` version or API version has no such property in its schema | Use `azapi` 2.14 or later with the preview API |
| `403 ForbiddenByConnection` when creating the key | The vault name resolved to its public address, or the private one is unreachable | Fix DNS forwarding and routing before applying |
| Key "already exists, needs to be imported" | The key was created, but reading it back failed while DNS settled, so it never reached state | `tofu import azurerm_key_vault_key.topic <key-id>`, then apply |
| No keys listed in the vault for your own user | Only the deploying identity has a policy that allows it | Expected. The key is not missing |

## What has been tested

An earlier version was deployed in July 2026 with `enable_cmk = false` and
destroyed a week later. It proved the private Key Vault path: the key was created
from on premises over a VPN. **The topic was never encrypted with the
customer-managed key**: the feature registration was still pending.

This public copy changed resource names, added a random suffix, made the hub inputs
required, places the private endpoints in the hub's region, can use an existing
Event Grid DNS zone, turned off topic access keys, removed unused key permissions,
and validates the topic against the provider's schema. It has passed offline
validation and mocked tests, **not** a fresh Azure deployment. Publishing with an
Entra ID token has not been tested either.
