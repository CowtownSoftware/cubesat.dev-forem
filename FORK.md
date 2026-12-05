# cubesat.dev fork

`main` is upstream [forem/forem](https://github.com/forem/forem) plus the changes below. Keep edits to upstream files small, and list every one here so merging upstream stays easy.

## Changes to upstream files

| File | Change |
| --- | --- |
| `app/helpers/application_helper.rb` | `LARGE_USERBASE_THRESHOLD` is 10000, so the member count stays hidden until the site has 10,000 members. |
| `spec/helpers/application_helper_spec.rb` | Expects the new threshold. |
| `app/views/layouts/_footer.html.erb` | The AGPL source link points to this repository. The DEV and Rails links are removed. |
| `config/locales/views/main/{en,fr,pt}.yml` | Shorter footer text to match. |

## Added files

| File | Purpose |
| --- | --- |
| `.github/workflows/cubesat-image.yml` | Builds the production image from `main` and pushes it to GitHub Container Registry. |
| `FORK.md` | This file. |

## Dropped from the 2024 fork

- AdSense snippet. To add ads, paste the snippet into the admin setting for custom head HTML.
- Skipping some scripts for signed-out visitors. Upstream now loads search and comment scripts lazily, and signed-out readers of public posts need embeds and comments to work.
- Vendored nokogiri 1.13.2 gems.
- The Docker Hub workflow for `main-sujanstha`, replaced by `cubesat-image.yml`.

## Content access (members-only posts)

Lets the site be public while full posts stay members-only. Visitors see the first paragraphs and a sign-up prompt. Nothing changes until the `content_access` feature flag is on and the site is public (Config, "public" setting). Admins manage it at Admin, Content manager, Content access, on each post's admin page, and on each tag's admin page.

How it decides:

- Every article stores `access_level`: `public`, `members` or `subscribers`.
- A per-post override wins. Otherwise the most open matching rule (by tag, author or organization) wins. Otherwise the site default (`members`).
- Readers: signed out is public, any member is members, admins and `base_subscriber` are subscribers. Authors, co-authors, admins and super moderators can always read.
- A tag can be restricted. Then only admins, its moderators, members with the `tag_contributor` role on it, and the roles the admin ticks can add it to a post.

What a reader below the post's level gets: the snippet on the page, no comments, no JSON-LD body, the snippet in RSS and the API, no match in search, and no comment previews in the home feed. Gated pages are sent with `Cache-Control: private, no-store`. `spec/requests/content_access/leak_spec.rb` checks every path; add new ways of reading posts to it.

New files: `app/models/content_access.rb`, `app/models/content_access/`, `app/models/content_access_rule.rb`, `app/models/settings/content_access_defaults.rb`, `app/workers/content_access/`, `app/controllers/concerns/content_access_gate.rb`, `app/helpers/content_access_helper.rb`, `app/controllers/admin/content_access_rules_controller.rb`, `app/controllers/admin/tags/{content_access,contributors}_controller.rb`, `app/views/content_access/`, `app/views/admin/content_access/`, `app/views/admin/content_access_rules/`, `config/locales/content_access/`, three migrations dated 20261205, and specs under `spec/models/content_access_spec.rb`, `spec/requests/content_access/` and `spec/requests/admin/content_access_spec.rb`.

Changes to upstream files:

| File | Change |
| --- | --- |
| `app/models/article.rb` | Includes `ContentAccess::ArticleAccess`. |
| `app/models/role.rb`, `spec/models/role_spec.rb` | Adds the `tag_contributor` role. |
| `db/schema.rb` | The new columns and tables. |
| `app/controllers/application_controller.rb` | Includes `ContentAccessGate`. |
| `app/controllers/stories_controller.rb` | Gates the article page, the agent view and the JSON-LD body. |
| `app/views/articles/show.html.erb` | Renders the snippet and hides comments when locked. |
| `app/controllers/comments_controller.rb` | Comment pages of a locked post redirect to the post. |
| `app/controllers/articles_controller.rb`, `app/views/articles/feed.rss.builder` | RSS uses the snippet; skips the native serializer while the feature is active. |
| `app/controllers/concerns/api/articles_controller.rb`, `app/views/api/v{0,1}/articles/show.json.jbuilder` | API show returns the snippet to readers below the level; search only returns readable posts. |
| `app/controllers/concerns/api/comments_controller.rb` | No comments for a locked post. |
| `app/controllers/search_controller.rb`, `app/services/search/{article,comment}.rb` | Search takes a `reader:` and filters by it. |
| `app/controllers/stories/feeds_controller.rb`, `app/services/stories/feed_serializer.rb` | Drops comment previews for locked posts and keeps their cache entries apart. |
| `app/controllers/admin/articles_controller.rb`, `app/views/admin/articles/_article_item.html.erb` | Per-post override. |
| `app/views/admin/tags/edit.html.erb`, `config/routes/admin.rb`, `app/models/admin_menu.rb` | Admin pages and menu entry. |

## Email connection security (Cloudflare Email Sending, Resend)

Admin, Settings, Email Server Settings (SMTP) has a "Connection security" choice: Automatic (the default), STARTTLS, or implicit TLS. Upstream only speaks STARTTLS, so servers that only accept implicit TLS on port 465, such as Cloudflare Email Sending, could not be used. Automatic uses implicit TLS on port 465 and keeps upstream's STARTTLS behavior on every other port, so existing setups don't change. The env var `SMTP_CONNECTION_SECURITY` sets the default.

Provider settings:

- Cloudflare Email Sending: address `smtp.mx.cloudflare.net`, port `465`, user name `api_token`, password a Cloudflare API token with Email Sending: Edit, authentication `plain`, connection security Automatic or implicit TLS. The from address must be on a domain onboarded for Email Sending.
- Resend: address `smtp.resend.com`, port `587`, user name `resend`, password a Resend API key, authentication `plain`, connection security Automatic. Port 465 or 2465 with implicit TLS also works.

Changes to upstream files:

| File | Change |
| --- | --- |
| `app/models/settings/smtp.rb` | Adds the `connection_security` setting and turns it into the mail gem's `tls` and `enable_starttls` options. |
| `app/lib/constants/settings/smtp.rb`, `app/helpers/settings_helper.rb`, `app/views/admin/settings/forms/_smtp.html.erb` | Shows the choice in the admin form. |
| `config/locales/lib/{en,fr,pt}.yml` | Its description and option names. |
| `.env_sample` | Documents `SMTP_CONNECTION_SECURITY`. |
| `spec/models/settings/smtp_spec.rb`, `spec/requests/admin/configs_spec.rb` | Tests for it. |

## Updating from upstream

Merge, never rebase or squash, so the history stays shared with upstream and the next update stays small:

```bash
git fetch upstream main
git switch -c forem-update-$(date +%F) origin/main
git merge upstream/main
```

Then open a pull request into `main` and merge it with "Create a merge commit".
