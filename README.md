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

## Not covered

Creating the hub, event subscriptions and their delivery, publisher role
assignments, key rotation policy, and monitoring.

## License

[MIT](LICENSE)
