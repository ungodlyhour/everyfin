# The provider has no resource for registrations, so the domain itself was registered through Cloudflare's
# Registrar API on 2026-12-25, with automatic renewal. Everything else about it is here.
data "cloudflare_zones" "everyfin_org" {
  name = "everyfin.org"
}

locals {
  account      = one(data.cloudflare_zones.everyfin_org.result[*].account.id)
  everyfin_org = one(data.cloudflare_zones.everyfin_org.result[*].id)
}

# Fastmail looks after the mail.
resource "cloudflare_dns_record" "mx" {
  for_each = { "in1-smtp.messagingengine.com" = 10, "in2-smtp.messagingengine.com" = 20 }

  zone_id  = local.everyfin_org
  name     = "everyfin.org"
  type     = "MX"
  content  = each.key
  priority = each.value
  ttl      = 1
}

resource "cloudflare_dns_record" "dkim" {
  for_each = toset(["fm1", "fm2", "fm3"])

  zone_id = local.everyfin_org
  name    = "${each.key}._domainkey.everyfin.org"
  type    = "CNAME"
  content = "${each.key}.everyfin.org.dkim.fmhosted.com"
  proxied = false
  ttl     = 1
}

# Nobody but Fastmail may send in the name of the domain. "~all" and not "-all", so that mail that somebody forwards still
# gets as far as the check of its signature, which is what counts below.
resource "cloudflare_dns_record" "spf" {
  zone_id = local.everyfin_org
  name    = "everyfin.org"
  type    = "TXT"
  content = "\"v=spf1 include:spf.messagingengine.com ~all\""
  ttl     = 1
}

resource "cloudflare_dns_record" "dmarc" {
  zone_id = local.everyfin_org
  name    = "_dmarc.everyfin.org"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s\""
  ttl     = 1
}

# A Jellyfin server with free films, which those who look at the app for a shop can sign in to. Where it stands is not written
# here. "proxied" stays off, because Cloudflare does not want whole films to go through its network.
variable "demo_server" {
  description = "The name that the demo server's place already has."
  type        = string
  sensitive   = true
}

resource "cloudflare_dns_record" "demo" {
  zone_id = local.everyfin_org
  name    = "demo.everyfin.org"
  type    = "CNAME"
  content = var.demo_server
  proxied = false
  ttl     = 1
}

# Nothing answers at this address (RFC 6666). Cloudflare sends whoever asks to everyfin.org first, see infra/access.
resource "cloudflare_dns_record" "www" {
  zone_id = local.everyfin_org
  name    = "www.everyfin.org"
  type    = "AAAA"
  content = "100::"
  proxied = true
  ttl     = 1
}
