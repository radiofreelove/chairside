# Zero-JS Website

`apps/chairside_site` builds 9 static HTML routes using Jaspr `^0.23.5` into `apps/chairside_site/build/site/` with zero `<script`, zero `<style`, and zero inline `style="..."` attributes under `Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'self'`. Deployed via pure-Dart BLAKE3 Cloudflare Direct Upload (`chairside-site`) with `observability.enabled = false`.
