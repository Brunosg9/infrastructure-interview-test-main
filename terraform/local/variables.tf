variable "cluster_name" {
  description = "Name of the kind cluster. Differs from the scripts' default so both can coexist."
  type        = string
  default     = "posts-tf"
}

variable "namespace" {
  description = "Namespace of the application."
  type        = string
  default     = "posts"
}

variable "image_repository" {
  description = "Image repository of the application."
  type        = string
  default     = "posts-api"
}

variable "image_tag" {
  description = "Image tag to deploy. Use a unique tag per build so changes roll out."
  type        = string
  default     = "tf-local"
}

variable "build_image" {
  description = "Build the image from this repository and side-load it into kind. Set to false to pull a published image."
  type        = bool
  default     = true
}

variable "envoy_gateway_version" {
  type    = string
  default = "1.10.0"
}

variable "metrics_server_chart_version" {
  type    = string
  default = "3.14.0"
}

variable "cloud_provider_kind_version" {
  type    = string
  default = "v0.12.0"
}
