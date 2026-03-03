# Google AR Load Balancer Terraform

This Terraform configuration deploys a regional external managed HTTP(S) load balancer on Google Cloud that routes traffic to Private Service Connect (PSC) Network Endpoint Groups (NEGs) per-region and per-format.

Key features
- Deploys a VPC (`lb-network-${var.dep_prefix}`) with regional subnets for load balancers and proxy-only subnets.
- Creates PSC regional NEGs that point to private services (`{format}.{region}.rep.pkg.dev`).
- Creates per-region backend services and regional URL maps with host/path matchers for multiple formats.
- Provisioned managed SSL certificates per-region with DNS authorizations and DNS record sets for validation.
- Allocates regional external IPs and regional target HTTPS proxies and forwarding rules.

Main resources created (high-level)
- `google_compute_network.lb_network` - Global VPC for load balancers
- `google_compute_subnetwork.lb_subnet` - Regional subnets for LB
- `google_compute_subnetwork.proxy_only_subnet` - Regional proxy-only subnets
- `google_compute_region_network_endpoint_group.ar_psc_neg` - PSC NEGs per region & format
- `google_compute_region_backend_service.ar_backend` - Backend services per region & format
- `google_compute_region_url_map.ar_url_map` - Regional URL maps and host/path matchers
- `google_certificate_manager_dns_authorization.dns_authorization` - Regional DNS authorizations
- `google_certificate_manager_certificate.ssl_certificate` - Regional managed certificates
- `google_dns_record_set.cname_auth` - DNS records for certificate validation
- `google_compute_region_target_https_proxy.ar_proxy` - Regional HTTPS proxies
- `google_compute_address.ar_ip` - Regional external IPs
- `google_compute_forwarding_rule.ar_proxy_forwarding_rule` - Regional forwarding rules
- `google_dns_record_set.dns_record` - A records for `{format}-{region}` endpoints

Usage
1. Populate `terraform.tfvars` or pass variables for:
  - `project_id`, `dep_prefix`, `regions` (list), `formats` (list), `domain`, `dns_zone_name`, `url_map_endpoint_format`.
2. Initialize and apply:

```bash
terraform init
terraform plan -out plan.tfplan
terraform apply plan.tfplan
```

Notes and assumptions
- `var.url_map_endpoint_format` should be a template containing `{region}` and `{format}` (for example: `{region}-{format}.example.com`).
- The first element of `var.formats` is treated as the default backend format in each region; remaining formats are added as host-specific rules.
- DNS zone referenced by `var.dns_zone_name` must exist and be managed in the same project (or appropriate permissions provided).
- Certificate issuance uses managed certificates with regional DNS authorizations; the module creates `google_dns_record_set.cname_auth` entries to satisfy validation.



```bash
gcloud artifacts repositories update "$REPO" \
  --project="$PROJECT" --location="$REGION" \
  --alternative-hostname="$HOST" --alternative-hostname-path-prefix="$PREFIX"
```

- Pulls a package from the alternative hostname:

```bash
docker pull "$HOST/$PREFIX/$PKG"
```

