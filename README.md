# Private Event Grid PoC

Terraform/OpenTofu example of an Azure Event Grid custom topic and a Key Vault
with no public network access, and an optional customer-managed key (CMK) for the
topic. The private endpoints go into a hub VNet you already have.

⚠️ An earlier version was deployed to Azure **without** the CMK binding
(`enable_cmk = true`), because the subscription feature it needs was still pending. See
[what has been tested](DEPLOYMENT.md#what-has-been-tested).

This is a proof of concept, not a production baseline or compliance
certification. All names, IDs and addresses here are examples.

## Architecture

![Private Event Grid architecture](architecture.png)

The image is rendered from [architecture.mmd](architecture.mmd):

```sh
npx --yes --package @mermaid-js/mermaid-cli mmdc -i architecture.mmd -o architecture.png -b white -s 2
```

## How it works, and where it stops

1. OpenTofu creates the encryption key through the Key Vault's private endpoint, so the
   machine running it needs private access.
2. A publisher in the hub network, or connected to it, resolves the topic's name to a
   private address and sends events with an Entra ID token.
3. With `enable_cmk = true`, the topic uses its own identity to reach the key.

| Do not assume | Because |
|---------------|---------|
| Events stay private end to end | The private endpoint covers publishing. Event Grid [cannot push events](https://learn.microsoft.com/azure/event-grid/consume-private-endpoints) to a handler over a private endpoint |
| The topic uses your key after the first apply | `enable_cmk` is off by default. The key exists, but Microsoft-managed keys encrypt the topic |
| Reaching the private endpoint is enough to publish | The publisher also needs the EventGrid Data Sender role, which this stack does not assign |

## What has been tested

| Check | Result |
|-------|--------|
| Create the key from on premises through the private endpoint | Worked live, July 2026, earlier version |
| Private topic with Microsoft-managed keys | Deployed live, same version |
| Tear down | Completed live, a week later |
| Encrypt the topic with your key | **Never tested on Azure** |
| Publish with an Entra ID token | Not tested |
| This public copy | Offline validation and mocked tests only |

Details: [what has been tested](DEPLOYMENT.md#what-has-been-tested).

## Before you start

- OpenTofu or Terraform 1.9+ and the Azure CLI.
- An existing hub VNet in the same subscription, with a private endpoint subnet and a
  `privatelink.vaultcore.azure.net` DNS zone.
- A machine that reaches **and resolves** the hub's private endpoints.
- For your own key: the `CustomerManagedKeyFeature` registration. Request it early, it can
  stay pending for a long time.

Full list: [prerequisites](DEPLOYMENT.md#prerequisites).

## Layout

| Path | Purpose |
|------|---------|
| `main.tf` | Names, resource group, identity, topic |
| `keyvault.tf` | Private Key Vault, access policies, key |
| `network.tf` | Hub lookups, Event Grid DNS zone, private endpoints |
| [modules/private-endpoint](modules/private-endpoint/README.md) | Private endpoint with DNS zone group |
| [examples](examples/README.md) | Variable files for common setups |
| [tests](tests/poc.tftest.hcl) | Offline tests with mocked providers |
| [DEPLOYMENT.md](DEPLOYMENT.md) | Prerequisites, deploy, enable CMK, verify, lessons learned |

## Validate offline

No Azure credentials needed:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

## Deploy

⚠️ This creates billable resources: two private endpoints, a Key Vault, a private
DNS zone and an Event Grid topic.

You need an existing hub, and the machine running OpenTofu must reach the hub's
private endpoints. Read [DEPLOYMENT.md](DEPLOYMENT.md) first.

```sh
az login
export ARM_SUBSCRIPTION_ID="<your-subscription-id>"
cp terraform.tfvars.example terraform.tfvars   # set the hub names
tofu init
tofu plan
tofu apply
```

`terraform` works in place of `tofu`. State is local by default and can contain
sensitive values: configure a protected backend for anything shared, and never
commit it.

Tear down with `tofu destroy`, from a machine with the same private access. The
Key Vault has purge protection, so the deleted vault stays recoverable, and its
name reserved, for 7 days.

## Design choices

- **A custom topic, not a namespace.** The ARM schema for Event Grid namespaces has
  no encryption property. Custom topics have one.
- **`azapi` for the topic.** `azurerm_eventgrid_topic` has no encryption block.
- **CMK is a switch.** The feature needs registration that can take time, so the
  private topic can go first and the key be bound later.
- **User-assigned identity.** It can be given access to the key before the topic
  exists. A system-assigned identity cannot.
- **Access policies on the vault.** The deploying identity then needs no rights to
  create role assignments.
- **The hub owns the Key Vault DNS zone.** Destroying this stack cannot break DNS
  for other vaults.
- **Entra ID only.** Topic access keys and SAS tokens are off unless you set
  `enable_access_keys = true`.

## Lessons learned

The ones most likely to cost you time. Symptoms and fixes are in
[DEPLOYMENT.md](DEPLOYMENT.md#lessons-learned).

- **The stable API rejects the key.** `2025-02-15` returns a 409 at run time, so this stack
  uses `2025-07-15-preview`.
- **`403 ForbiddenByConnection` is usually DNS.** The vault's name resolved to its public
  address, or the private one could not be reached.
- **A key can exist but be missing from state.** If reading it back fails while DNS
  settles, import it instead of creating it again.

## Not covered

Creating the hub, event subscriptions and their delivery, publisher role
assignments, key rotation policy, and monitoring.

## License

[MIT](LICENSE)
