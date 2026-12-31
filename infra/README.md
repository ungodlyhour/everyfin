# What runs outside of the app

[OpenTofu](https://opentofu.org) looks after everyfin.org at Cloudflare. A change goes through a pull request that shows its plan. It is applied by hand once that is merged.

| Folder | What it looks after | Its key |
| --- | --- | --- |
| `domain` | The records of everyfin.org, the files of `site/public` there, with their headers, and the code of the meeting point (`meet`) | The one that `access` makes: the records of this domain, what is in these two Workers, nothing else |
| `access` | That key, the Worker that hands out the files, the one of the meeting point, and their ties to the domain | One of the account that may make others. Only needed when something in this folder changes |

```sh
export AWS_ENDPOINT_URL_S3=… AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=…   # The bucket with the states
export TF_CLI_ARGS_init=-backend-config=bucket=…
export TF_VAR_state_passphrase=…
export CLOUDFLARE_API_TOKEN=…
export TF_VAR_demo_server=…   # For domain
tofu -chdir=infra/domain init
tofu -chdir=infra/domain plan
```

- `domain` wants the app to try out, which git does not have: `tool/setup.sh web`, `tool/build_web.sh` and `tool/build_try.py` make it, see `site/README.md`. Without it, or with one that was made of other code, there is no plan.
- That folder, `site/public/try`, may be built in any checkout of the same code, also on another computer. It is copied as a whole then: `rsync -a --delete <checkout>/site/public/try/ site/public/try/`. A link to it does not do.
- Everything in `site/public` goes online, also what git does not know. `git status --short --ignored site` may show `site/public/try/` and nothing else. A checkout from before the app to try out knows nothing of that folder, so remove it before going back to one.
- The page, the app to try out and the headers are one version at Cloudflare and appear together. A new one replaces `cloudflare_worker_version.site` and `cloudflare_workers_deployment.site`, and nothing else in the plan.
- The version before stays online until the new one is whole. If `apply` ends early, or refuses because a file has changed since the plan, plan again: that shows two to add and none to destroy.
- From nothing it takes `access`, `domain`, and `access` again: Cloudflare ties a domain to a Worker only once that has something in it. The meeting point then takes `domain` twice, the first time without the line `MEETINGS` in `meet.tf`: Cloudflare makes its class with the first version, and lets none name it before.
- Whoever can read the states has the key for `domain`: `tofu -chdir=infra/access output -raw domain_token`.
- The states are encrypted with a passphrase of this project, and lie in the folder `everyfin/` of a bucket that other projects use as well.
- No ID of an account, no name of a bucket and no key belongs into this folder: the repository is public. GitHub has none of them either, so nothing there can change the domain.
