# cubesat.dev fork

This branch is upstream [forem/forem](https://github.com/forem/forem) plus the changes below. Keep edits to upstream files small, and list every one here so a rebase onto upstream stays easy.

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
| `.github/workflows/cubesat-image.yml` | Builds the production image from `cubesat-main` and pushes it to GitHub Container Registry. |
| `FORK.md` | This file. |

## Dropped from the 2024 fork

- AdSense snippet. To add ads, paste the snippet into the admin setting for custom head HTML.
- Skipping some scripts for signed-out visitors. Upstream now loads search and comment scripts lazily, and signed-out readers of public posts need embeds and comments to work.
- Vendored nokogiri 1.13.2 gems.
- The Docker Hub workflow for `main-sujanstha`, replaced by `cubesat-image.yml`.

## Updating from upstream

```bash
git fetch upstream main
git rebase upstream/main cubesat-main
```
