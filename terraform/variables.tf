variable "cluster_name" {
  description = "Nom du cluster Kind local"
  type        = string
  default     = "flipper-local"
}

variable "k8s_version" {
  description = "Version de l'image Kubernetes utilisée par Kind"
  type        = string
  default     = "v1.31.0"
}
