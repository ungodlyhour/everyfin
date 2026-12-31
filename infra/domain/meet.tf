# infra/access has the Worker itself. A change of the file makes a new version.
resource "cloudflare_worker_version" "meet" {
  account_id         = local.account
  worker_id          = "everyfin-meet"
  compatibility_date = "2026-12-25"
  main_module        = "worker.js"

  modules = [{
    name         = "worker.js"
    content_type = "application/javascript+module"
    content_file = "${local.root}/meet/worker.js"
  }]

  exports = {
    Meeting = {
      type    = "durable-object"
      storage = "sqlite"
    }
  }

  bindings = [
    { name = "MEETINGS", type = "durable_object_namespace", class_name = "Meeting" },
    { name = "LIMIT", type = "ratelimit", namespace_id = "1", simple = { limit = 60, period = 60 } },
  ]
}

resource "cloudflare_workers_deployment" "meet" {
  account_id  = local.account
  script_name = "everyfin-meet"
  strategy    = "percentage"

  versions = [{
    percentage = 100
    version_id = cloudflare_worker_version.meet.id
  }]
}
