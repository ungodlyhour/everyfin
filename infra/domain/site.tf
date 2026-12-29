locals {
  root = "${path.module}/../.."
  try  = "${local.root}/site/public/try"
  # Of what the app to try out has to be made, and which files it has, counted as tool/build_try.py does. Git does not have it.
  try_sources = {
    for part, paths in jsondecode(file("${local.root}/site/try/sources.json")) : part => sha256(join("\n", sort(flatten([
      for path in paths : [for name in fileset(local.root, "{${path},${path}/**}") : "${filesha256("${local.root}/${name}")} ${name}"]
    ]))))
  }
  try_files   = sha256(join("\n", sort([for name in fileset(local.try, "**") : "${filesha256("${local.try}/${name}")} ${name}" if name != "made-of.json"])))
  try_made_of = try(jsondecode(file("${local.try}/made-of.json")), null)
}

# infra/access has the Worker itself. A change of a file makes a new version.
resource "cloudflare_worker_version" "site" {
  account_id         = local.account
  worker_id          = "everyfin-org"
  compatibility_date = "2026-12-25"

  assets = {
    directory = "${path.module}/../../site/public"
    config    = { not_found_handling = "404-page" }
  }

  # Beside the folder and not in it: the provider would hand it out like any other file, and do nothing it says.
  modules = [{
    name         = "_headers"
    content_type = "text/plain"
    content_file = "${path.module}/../../site/_headers"
  }, {
    name         = "_redirects"
    content_type = "text/plain"
    content_file = "${path.module}/../../site/_redirects"
  }]

  lifecycle {
    precondition {
      condition     = local.try_made_of == null ? false : local.try_made_of == merge(local.try_sources, { files = local.try_files })
      error_message = "site/public/try is missing, not whole, or made of something else than this checkout. tool/build_web.sh and tool/build_try.py make it."
    }
    precondition {
      condition     = fileexists("${local.root}/site/public/linux/apt/InRelease") && fileexists("${local.root}/site/public/linux/rpm/repodata/repomd.xml")
      error_message = "site/public/linux is missing, and apt and dnf would find nothing any more. tool/packages.py makes it for the newest release."
    }
  }
}

resource "cloudflare_workers_deployment" "site" {
  account_id  = local.account
  script_name = "everyfin-org"
  strategy    = "percentage"

  versions = [{
    percentage = 100
    version_id = cloudflare_worker_version.site.id
  }]
}
