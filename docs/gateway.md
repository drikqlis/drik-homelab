# Gateway API (Envoy Gateway)

Replaces ingress-nginx (retired upstream 2026-03). Migration in progress: Ingresses still serve on .11/.12 until the cutover.

- `kubernetes/main/apps/envoy-gateway/`: HelmRelease `gateway-helm` (OCI `docker.io/envoyproxy`), ns `envoy-gateway`. The chart installs the Gateway API CRDs (experimental channel, as Envoy Gateway ships them) and its own; `crds: CreateReplace` updates them on upgrade. Backend API enabled (FQDN backends).
- `kubernetes/main/apps/gateways/` (Kustomization `gateways`, dependsOn envoy-gateway + cert-manager): GatewayClass `envoy`, Gateways `public` and `internal`, each with an EnvoyProxy (own Envoy Deployment + LoadBalancer Service, IP via kube-vip annotation), HTTP listener with a 308 redirect to HTTPS, HTTPS listener `*.drik.it`.
- TLS: one wildcard Certificate `drik-it-wildcard` (DNS-01, letsencrypt-prod) for both Gateways. A new app needs only an HTTPRoute in its app dir (`parentRefs` gateway `public` or `internal` in ns `envoy-gateway`, sectionName `https`).
- Routes: `kubernetes/main/apps/<app>/<app>-httproute.yaml` (hostname, Gateway, backend Service + numeric port); valetudo (outside the cluster) in `apps/gateways/gateways-valetudo.yaml` via a Backend (FQDN).
- Per Gateway: ClientTrafficPolicy sets HSTS (`max-age=31536000; includeSubDomains`, as nginx did), BackendTrafficPolicy `requestTimeout: 0s` (no total request limit, like nginx) + `streamIdleTimeout: 3600s` (requestTimeout 0s alone also turns the idle timeout off; nginx had 60 s). Longer idle: a BackendTrafficPolicy on the route (bazarr 9000s, dagonite-empire-dev 1800s); a route policy replaces the Gateway one, so repeat `requestTimeout: 0s`.
- No request body size limit (Envoy streams uploads).
- Client IPs: apps see 10.0.x (LB Services use externalTrafficPolicy Cluster), same as with nginx.
- Test IPs during the migration: public .14; internal Gateway on .12 since the cutover (nginx-internal moved to .17 for comparison until its removal). Test without DNS: `curl --resolve host.drik.it:443:192.168.101.14 https://host.drik.it/`.
- Gotcha: the cluster DNS domain is `cluster.drik.it`; charts that default to `cluster.local` (Envoy Gateway: `kubernetesClusterDomain`) break in-cluster names (Envoy could not reach the xDS server: "no healthy upstream", DNS not_found).
