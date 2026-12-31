# Where a TV and a phone find each other, see the folder meet. infra/domain puts the code there.
resource "cloudflare_worker" "meet" {
  account_id = local.account
  name       = "everyfin-meet"

  # Not even that somebody was there is written down.
  observability = { enabled = false }

  subdomain = {
    enabled          = false
    previews_enabled = false
  }
}

resource "cloudflare_workers_custom_domain" "meet" {
  account_id = local.account
  zone_id    = local.everyfin_org
  hostname   = "meet.everyfin.org"
  service    = cloudflare_worker.meet.name
}
