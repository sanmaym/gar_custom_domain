# Replace with the variables relevant to you.
project_id = "ymail-compute-prj-1" #
formats = ["docker"]
dep_prefix = "salt2"
url_map_endpoint_format = "{region}-{format}.sanmaym.demo.altostrat.com"
regions = ["us-east1", "europe-west2"]
#
# e.g. "terraform import google_dns_managed_zone.parent_zone projects/ar-private-regions-test/managedZones/kavala-team-dev"
domain = "sanmaym.demo.altostrat.com"
dns_zone_name= "sanmaymdomain" 