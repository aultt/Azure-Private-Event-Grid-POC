# Examples

Variable files for the root module. Copy one to a `.tfvars` file (ignored by
Git), edit it, and pass it with `-var-file`.

| File | Shows |
|------|-------|
| `cmk.tfvars.example` | Customer-managed key on the topic, once the feature is registered |
| `existing-dns-zone.tfvars.example` | Hub that already has the Event Grid private DNS zone |

```sh
cp examples/cmk.tfvars.example cmk.tfvars
tofu plan -var-file=cmk.tfvars
```
