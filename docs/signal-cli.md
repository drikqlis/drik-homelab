# signal-cli

signal-cli-rest-api (`bbernhard/signal-cli-rest-api:0.101`), ns `signal-cli`, ingress `signal.drik.it` (nginx-internal only, 192.168.101.12), **mode json-rpc**.
Chart: `signal-cli` 0.1.* from `drik-homelab-helm-charts` (≥0.1.6: `mode` value; `AUTO_RECEIVE_SCHEDULE` only in normal mode); values in `kubernetes/main/apps/signal-cli/signal-cli-values.yaml`.

- Registered account: +48603682809 (bot). User's phone: +48794588214.
- Consumers: `scripts/dagonite_empire_posts.py --send` (send only), Claude Code updates + reply listener (`~/.claude/signal/` on mk-x870, websocket `/v1/receive/{number}`).
- json-rpc: incoming messages only reach a connected websocket client; nothing is queued for later.
- The image reads `MODE` (uppercase), and exits if `AUTO_RECEIVE_SCHEDULE` is set in json-rpc mode.
- 0.98 couldn't create groups or decrypt incoming messages. Data backup before the 0.101 upgrade: `~/.local/share/backups/signal-cli-data-20261123.tgz` on mk-x870.
- From a PC with Mullvad on, `*.drik.it` doesn't resolve.

## Auth proxy (2026-11-23)
- Chart ≥ 0.1.7 `proxy.enabled`: token proxy sidecar (`files/auth-proxy.py`) on 8081; Service/Ingress point to it; NetworkPolicy `signal-cli-proxy-only` blocks the API port 8080 from outside the pod.
- Tokens: 1Password Secure Note `signal-cli-secret-values` (vault Kubernetes) → HelmRelease `valuesFrom` Secret `notesPlain` → `proxy.tokens` → Secret `signal-cli-proxy-tokens`. Key = sha256 of token; rule `{name, number, recipients, allow}`; allow default send/react/receive, extra read/groups/delete; `admin: true` = all.
- Admin calls: `kubectl -n signal-cli port-forward deploy/signal-cli 8080` (direct API, no token).
- Bot left groups Bonefyre and testy (2026-11-23). scripts/dagonite_empire_posts.py needs a token now.
