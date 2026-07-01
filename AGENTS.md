# AGENTS.md

## Purpose

This project is a fork-oriented build workspace for `php74-aarch64`.
The current goal is to make Linux container builds practical for:

- `linux/386`
- `linux/amd64`
- `linux/arm64`

Primary target images are under `docker/php*/7.4` and especially `docker/php-official/7.4`.

## Working Rules

1. Treat `docker/` as generated output.
2. Prefer editing templates in `template/` and provisioning data in `provisioning/` or `conf/`.
3. Regenerate generated files with `make provision` after template changes.
4. Do not manually rewrite generated Dockerfiles unless the task is explicitly a one-off local experiment.
5. Keep changes ASCII-only unless an existing file already requires other characters.

## Multi-Arch Policy

1. Use Docker Buildx for release builds.
2. Default supported platforms are `linux/386,linux/amd64,linux/arm64`.
3. Be careful with `linux/386`: some upstream base images or dependencies may stop publishing that variant, so verify base image availability before calling a build "portable".
4. Prefer pushing shared base images first, then build dependent images against your own registry namespace.

## Important Paths

- `docker/`: generated Docker build contexts
- `template/`: source templates for generated Dockerfiles
- `provisioning/`: image provisioning assets
- `build-local.sh`: legacy local build helper
- `scripts/buildx-multiarch.sh`: preferred multi-arch helper for remote/release builds

## Recommended Build Workflow

1. Make template/provisioning changes.
2. Run `make provision` if generated Dockerfiles must be refreshed.
3. Build and push the base image first, for example `php:7.4`.
4. Build and push dependent images such as `php-nginx:7.4` and `php-apache:7.4`.
5. Use your own registry prefix for downstream `FROM webdevops/...` references when publishing custom images.

## Remote Builder Guidance

1. Use a stronger Linux machine or VM as the main Buildx host.
2. Log in to the target registry on that machine before building.
3. Reuse one named Buildx builder instead of recreating it every run.
4. Prefer `--push` over `--load` for multi-arch images.

## Safety Notes

1. This repo is MIT-licensed upstream, but keep the license notice when redistributing source.
2. Building old PHP 7.4 images can fail because upstream package mirrors or architecture support may disappear over time.
3. If `linux/386` fails, confirm whether the failure is from your Dockerfile logic or from an unavailable upstream image/package.
