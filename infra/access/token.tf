data "cloudflare_zones" "everyfin_org" {
  name = "everyfin.org"
}

data "cloudflare_account_api_token_permission_groups_list" "zone" {
  account_id = local.account
  scope      = "com.cloudflare.api.account.zone"
}

data "cloudflare_account_api_token_permission_groups_list" "worker" {
  account_id = local.account
  scope      = "com.cloudflare.edge.worker.script"
}

locals {
  account      = one(data.cloudflare_zones.everyfin_org.result[*].account.id)
  everyfin_org = one(data.cloudflare_zones.everyfin_org.result[*].id)
  permissions = { for group in concat(
    data.cloudflare_account_api_token_permission_groups_list.zone.result,
    data.cloudflare_account_api_token_permission_groups_list.worker.result,
  ) : group.name => group.id }
}

# It may change the records of this one zone and what is in these two Workers. It cannot sell, move or delete the domain,
# and no other domain or Worker of the account is in its reach.
#
# Provider 5.30.0 mixes up policies when it changes a key in place (cloudflare/terraform-provider-cloudflare#7547).
# Make a new one instead: tofu plan -replace=cloudflare_account_token.domain
resource "cloudflare_account_token" "domain" {
  account_id = local.account
  name       = "everyfin.org"

  policies = [
    {
      effect            = "allow"
      permission_groups = [for name in ["DNS Write", "Zone Read"] : { id = local.permissions[name] }]
      resources         = jsonencode({ "com.cloudflare.api.account.zone.${local.everyfin_org}" = "*" })
    },
    {
      effect            = "allow"
      permission_groups = [{ id = local.permissions["Individual Workers Editor"] }]
      resources = jsonencode({
        "com.cloudflare.api.account.${local.account}" = {
          for worker in [cloudflare_worker.site, cloudflare_worker.meet] :
          "com.cloudflare.edge.worker.script.${worker.id}" => "*"
        }
      })
    },
  ]
}

output "domain_token" {
  description = "CLOUDFLARE_API_TOKEN for infra/domain."
  value       = cloudflare_account_token.domain.value
  sensitive   = true
}
