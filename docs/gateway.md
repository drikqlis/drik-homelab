# Gateway API (Envoy Gateway)

Replaced ingress-nginx (retired upstream 2026-03) on 2026-12-06. No Ingress objects or IngressClass remain; chart `ingress` blocks were removed from the values (chart default: off).

- `kubernetes/apps/envoy-gateway/`: chart `gateway-helm` (OCI `docker.io/envoyproxy`), ns `envoy-gateway`. The chart installs the Gateway API CRDs (experimental channel, as Envoy Gateway ships them) and its own. Backend API enabled (FQDN backends).
- `gateway-*.yaml` in the same folder: GatewayClass `envoy`, Gateways `public` and `internal`, each with an EnvoyProxy (own Envoy Deployment + LoadBalancer Service, IP via kube-vip annotation), HTTP listener with a 308 redirect to HTTPS, HTTPS listener `*.drik.it`.
- TLS: one wildcard Certificate `drik-it-wildcard` (DNS-01, letsencrypt-prod) for both Gateways. A new app needs only an HTTPRoute in its app dir (`parentRefs` gateway `public` or `internal` in ns `envoy-gateway`, sectionName `https`). Also add its address to the `sites` check in `kubernetes/apps/monitoring/scrapes.yaml` (no automatic discovery of HTTPRoutes). An internal hostname also needs a DNS override in OPNsense (Unbound) to the internal gateway's address, like `argo.drik.it`, made in the GUI.
- Routes: `kubernetes/apps/<app>/httproute.yaml` (hostname, Gateway, backend Service + numeric port); valetudo (outside the cluster) in `envoy-gateway/gateway-valetudo.yaml` via a Backend (FQDN).
- Per Gateway: ClientTrafficPolicy sets HSTS (`max-age=31536000; includeSubDomains`, as nginx did), BackendTrafficPolicy `requestTimeout: 0s` (no total request limit, like nginx) + `streamIdleTimeout: 3600s` (requestTimeout 0s alone also turns the idle timeout off; nginx had 60 s). Longer idle: a BackendTrafficPolicy on the route (bazarr 9000s, dagonite-empire-dev 1800s); a route policy replaces the Gateway one, so repeat `requestTimeout: 0s`.
- No request body size limit (Envoy streams uploads).
- Client IPs: apps see 10.0.x (LB Services use externalTrafficPolicy Cluster), same as with nginx.
- IPs: public Gateway 192.168.101.11 (WAN port forward 80/443, OPNsense alias `nginx_ingress`), internal 192.168.101.12 (shared with the authentik LDAP outpost, alias `nginx_ingress_internal`). Change an IP in the EnvoyProxy (`loadBalancerIP` + kube-vip annotation).
- Certificates outside the wildcard: `authentik/authentik-certs` (auth + ldap.auth.drik.it, mounted into authentik for the LDAP outpost) is its own Certificate in `apps/authentik/`.
- Gotcha: the cluster DNS domain is `cluster.drik.it`; charts that default to `cluster.local` (Envoy Gateway: `kubernetesClusterDomain`) break in-cluster names (Envoy could not reach the xDS server: "no healthy upstream", DNS not_found).
