locals {
  # Create all permutations of regions and formats and flatten into a list.
  region_format_combinations = flatten([
    for region in var.regions : [
      for format in var.formats : {
        region = region
        format = format
      }
    ]
  ])

  # For use in the URL map, the first format in the list is the default format.
  first_format  = var.formats[0]
  other_formats = slice(var.formats, 1, length(var.formats))

  # Create a map of regions to map of formats to a url map endpoint.
  # Modify logic as needed for your url map endpoint variables.
  # This logic works for the url_map_endpoint_format, "{region}-{format}.kavala-team.dev".
  regions_to_formats_to_endpoints = {
    for region in var.regions : region => {
      for format in var.formats : format => replace(
        replace(var.url_map_endpoint_format, "{region}", region),
        "{format}", format
      )
    }
  }
}

# Create a network endpoint group for each region and format combination.
resource "google_compute_region_network_endpoint_group" "ar_psc_neg" {
  for_each = {
    for idx, region_format in local.region_format_combinations : "${region_format.format}-${region_format.region}" => region_format
  }

  name    = "ar-psc-neg-${var.dep_prefix}-${each.value.format}-${each.value.region}"
  project = var.project_id
  region  = each.value.region

  network_endpoint_type = "PRIVATE_SERVICE_CONNECT"
  psc_target_service    = "${each.value.format}.${each.value.region}.rep.pkg.dev"
}

# Create a backend service for each region and format combination, using the
# network endpoint group created above.
resource "google_compute_region_backend_service" "ar_backend" {
  for_each = {
    for idx, region_format in local.region_format_combinations : "${region_format.format}-${region_format.region}" => region_format
  }

  name    = "ar-backend-${var.dep_prefix}-${each.value.format}-${each.value.region}"
  project = var.project_id
  region  = each.value.region

  connection_draining_timeout_sec = 0
  load_balancing_scheme           = "EXTERNAL_MANAGED"
  port_name                       = "http"
  protocol                        = "HTTPS"
  session_affinity                = "NONE"
  timeout_sec                     = 30
  backend {
    balancing_mode  = "UTILIZATION"
    group           = google_compute_region_network_endpoint_group.ar_psc_neg["${each.value.format}-${each.value.region}"].id
    capacity_scaler = 1.0
  }
}

# Create a URL map for each region.
resource "google_compute_region_url_map" "ar_url_map" {
  for_each = toset(var.regions)

  name    = "ar-url-map-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  # The default backend service is the first format in var.formats.
  default_service = google_compute_region_backend_service.ar_backend["${local.first_format}-${each.key}"].id

  # Dynamic host rules for all other formats.
  dynamic "host_rule" {
    for_each = local.other_formats

    content {
      # Ex hosts: [us-east7-apt.kavala-team.dev]
      hosts = [local.regions_to_formats_to_endpoints[each.key][host_rule.value]]
      # Matches path_matcher name in the path_matcher resource below.
      path_matcher = "path-matcher-${host_rule.value}-${each.key}"
    }
  }

  # Dynamic path matchers creation for all other formats.
  dynamic "path_matcher" {
    for_each = local.other_formats

    content {
      default_service = google_compute_region_backend_service.ar_backend["${path_matcher.value}-${each.key}"].id
      # Ex name: path-matcher-apt-us-east7
      name = "path-matcher-${path_matcher.value}-${each.key}"
    }
  }
}

# Create a global VPC network.
resource "google_compute_network" "lb_network" {
  name    = "lb-network-${var.dep_prefix}"
  project = var.project_id

  auto_create_subnetworks                   = false
  network_firewall_policy_enforcement_order = "AFTER_CLASSIC_FIREWALL"
  routing_mode                              = "REGIONAL"
}

# Create a subnet for each region's load balancer.
resource "google_compute_subnetwork" "lb_subnet" {
  for_each = toset(var.regions)

  name    = "lb-subnet-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  # Note that the IP ranges can't conflict among regions or with below subnet.
  ip_cidr_range = "10.128.${index(var.regions, each.key) + 1}.0/24"
  network       = google_compute_network.lb_network.id
  purpose       = "PRIVATE"
}

# Create a subnet for each region's load balancer proxy.
resource "google_compute_subnetwork" "proxy_only_subnet" {
  for_each = toset(var.regions)

  name    = "proxy-only-subnet-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  # Note that the IP ranges can't conflict among regions or with above subnet.
  ip_cidr_range = "10.129.${index(var.regions, each.key) + 1}.0/24"
  network       = google_compute_network.lb_network.id
  purpose       = "REGIONAL_MANAGED_PROXY"
  role          = "ACTIVE"
}


# 1. Create a REGIONAL authorization for each region
resource "google_certificate_manager_dns_authorization" "dns_authorization" {
  for_each = toset(var.regions) # Create one for each region

  name     = "dns-auth-${var.dep_prefix}-${each.key}"
  project  = var.project_id
  location = each.key         # This is the fix: it now matches the region
  domain   = var.domain
}

# 2. Link the regional certificate to its specific regional authorization
resource "google_certificate_manager_certificate" "ssl_certificate" {
  for_each = toset(var.regions)
  project  = var.project_id
  name     = "ssl-cert-${var.dep_prefix}-${each.key}"
  location = each.key
  
  managed {
    domains = [var.domain, "*.${var.domain}"]
    dns_authorizations = [
      # Matches the certificate's region index to the authorization's region index
      google_certificate_manager_dns_authorization.dns_authorization[each.key].id
    ]
  }
}


resource "google_dns_record_set" "cname_auth" {
  # ADD THIS LINE
  for_each     = toset(var.regions) 
  
  project      = var.project_id
  managed_zone = var.dns_zone_name
  
  # ADD [each.key] TO THESE THREE LINES
  name    = google_certificate_manager_dns_authorization.dns_authorization[each.key].dns_resource_record[0].name
  type    = google_certificate_manager_dns_authorization.dns_authorization[each.key].dns_resource_record[0].type
  rrdatas = [google_certificate_manager_dns_authorization.dns_authorization[each.key].dns_resource_record[0].data]
  
  ttl     = 300
}

# Create a target HTTPS proxy for each region.
# The GCE forwarding rule will point to this proxy and the urlmap.
resource "google_compute_region_target_https_proxy" "ar_proxy" {
  for_each = toset(var.regions)

  name    = "ar-proxy-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  certificate_manager_certificates = [google_certificate_manager_certificate.ssl_certificate[each.key].id]
  url_map                          = google_compute_region_url_map.ar_url_map[each.key].id
}

# Create an IP address for each region's forwarding rule.
resource "google_compute_address" "ar_ip" {
  for_each = toset(var.regions)

  name    = "ar-ip-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}

# Create a forwarding rule to route traffic for an IP address to a target HTTPS
# proxy, and eventually all the way to the AR PSC NEG.
resource "google_compute_forwarding_rule" "ar_proxy_forwarding_rule" {
  for_each = toset(var.regions)

  name    = "ar-proxy-forwarding-rule-${var.dep_prefix}-${each.key}"
  project = var.project_id
  region  = each.key

  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  network               = google_compute_network.lb_network.id
  network_tier          = "PREMIUM"
  port_range            = "443"
  target                = google_compute_region_target_https_proxy.ar_proxy[each.key].id
  ip_address            = google_compute_address.ar_ip[each.key].address
}

# Create DNS records to route each region/format endpoint combination to the
# region's IP address.
resource "google_dns_record_set" "dns_record" {
  for_each = {
    for idx, region_format in local.region_format_combinations : "${region_format.format}-${region_format.region}" => region_format
  }

  name    = "${replace(replace(var.url_map_endpoint_format, "{region}", each.value.region), "{format}", each.value.format)}."
  project = var.project_id

  type         = "A"
  ttl          = 300
  managed_zone = var.dns_zone_name
  rrdatas      = [google_compute_address.ar_ip[each.value.region].address]
}

