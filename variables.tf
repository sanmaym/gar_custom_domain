variable "project_id" {
  description = "ID of the project."
  type        = string
  default     = "ymail-compute-prj-1"
}

variable "formats" {
  description = "List of Artifact Registry formats to create networking resources for."
  type        = list(string)
  # Note that the first format in this list is used as the default format for
  # the URL map.
  default = ["docker", "apt", "yum"]
}

variable "domain" {
  description = "Top-level domain to use for the SSL certificate, DNS zone, etc."
  type        = string
  default     = ""
}

variable "url_map_endpoint_format" {
  description = "The url map endpoint format, with variables dynamically replaced."
  type        = string
  default     = "{region}-{format}.kavala-team.dev"
}

variable "dep_prefix" {
  description = "prefix that can be appended to resources"
  type        = string
  default     = ""
}

variable "dns_zone_name" {
  description = "dns_zone_name"
  type        = string
  default     = ""
}


variable "regions" {
  description = "List of regions to create networking resources for."
  type        = list(string)
  default     = ["us-east1", "europe-west1"]
}