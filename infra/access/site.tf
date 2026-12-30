# Hands out the files of site/public and runs no code. infra/domain puts them there.
resource "cloudflare_worker" "site" {
  account_id = local.account
  name       = "everyfin-org"

  subdomain = {
    enabled          = false
    previews_enabled = false
  }
}

# A key for a single Worker cannot tie it to a domain, so this is here.
resource "cloudflare_workers_custom_domain" "site" {
  account_id = local.account
  zone_id    = local.everyfin_org
  hostname   = "everyfin.org"
  service    = cloudflare_worker.site.name
}

# Whoever asks for http is sent to https.
resource "cloudflare_zone_setting" "always_https" {
  zone_id    = local.everyfin_org
  setting_id = "always_use_https"
  value      = "on"
}

# "www" leads to the same page. infra/domain has its record.
resource "cloudflare_ruleset" "forward" {
  zone_id = local.everyfin_org
  name    = "To everyfin.org"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [{
    ref         = "www"
    description = "www to everyfin.org"
    expression  = "http.host eq \"www.everyfin.org\""
    action      = "redirect"
    action_parameters = {
      from_value = {
        status_code           = 301
        preserve_query_string = true
        target_url            = { expression = "concat(\"https://everyfin.org\", http.request.uri.path)" }
      }
    }
  }]
}
