# Declarative alternative to scripts/cluster-up.sh + scripts/deploy.sh:
# creates the 3-zone kind cluster, the platform add-ons and the application.
#
# Native providers manage the cluster, Helm releases, namespace and secrets.
# A few steps that have no provider equivalent for kind (side-loading the image,
# the cloud-provider-kind container, CRD-based manifests that must exist only
# after their CRDs are installed) use local-exec with docker/kind/kubectl.

locals {
  repo_root   = abspath("${path.module}/../..")
  zones       = ["zone-a", "zone-b", "zone-c"]
  kubecontext = "kind-${var.cluster_name}"
  image       = "${var.image_repository}:${var.image_tag}"
}

# --- Cluster ---------------------------------------------------------------

resource "kind_cluster" "this" {
  name           = var.cluster_name
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"
    }

    dynamic "node" {
      for_each = local.zones
      content {
        role   = "worker"
        labels = { "topology.kubernetes.io/zone" = node.value }
      }
    }
  }
}

resource "terraform_data" "cloud_provider_kind" {
  triggers_replace = [kind_cluster.this.id, var.cloud_provider_kind_version]

  provisioner "local-exec" {
    command = <<-EOT
      docker rm -f cloud-provider-kind >/dev/null 2>&1 || true
      docker run -d --name cloud-provider-kind --restart unless-stopped --network kind \
        -v /var/run/docker.sock:/var/run/docker.sock \
        registry.k8s.io/cloud-provider-kind/cloud-controller-manager:${var.cloud_provider_kind_version} \
        --gateway-channel=disabled --enable-default-ingress=false
    EOT
  }
}

# --- Platform add-ons ------------------------------------------------------

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  namespace  = "kube-system"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = var.metrics_server_chart_version
  set_list   = [{ name = "args", value = ["--kubelet-insecure-tls"] }]
}

resource "helm_release" "envoy_gateway" {
  name             = "envoy-gateway"
  namespace        = "envoy-gateway-system"
  create_namespace = true
  repository       = "oci://docker.io/envoyproxy"
  chart            = "gateway-helm"
  version          = var.envoy_gateway_version
  set              = [{ name = "deployment.replicas", value = "2" }]
  wait             = true
}

resource "terraform_data" "gateway" {
  triggers_replace = [helm_release.envoy_gateway.id, filesha256("${local.repo_root}/deploy/local/gateway.yaml")]
  depends_on       = [terraform_data.cloud_provider_kind]

  provisioner "local-exec" {
    command = <<-EOT
      kubectl --context ${local.kubecontext} apply -f ${local.repo_root}/deploy/local/gateway.yaml
      kubectl --context ${local.kubecontext} -n envoy-gateway-system wait --for=condition=Programmed gateway/public --timeout=300s
    EOT
  }
}

# --- Application -----------------------------------------------------------

resource "kubernetes_namespace_v1" "app" {
  metadata {
    name = var.namespace
    labels = {
      "gateway-access"                     = "public"
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
    }
  }
  depends_on = [kind_cluster.this]
}

resource "random_password" "db" {
  for_each = toset(["app", "root"])
  length   = 24
  special  = false
}

resource "kubernetes_secret_v1" "db" {
  metadata {
    name      = "posts-db"
    namespace = kubernetes_namespace_v1.app.metadata[0].name
  }
  data = {
    DB_NAME          = "posts"
    DB_USER          = "posts"
    DB_PASSWORD      = random_password.db["app"].result
    DB_ROOT_PASSWORD = random_password.db["root"].result
  }
}

resource "terraform_data" "mariadb" {
  triggers_replace = [kubernetes_secret_v1.db.id, filesha256("${local.repo_root}/deploy/local/mariadb.yaml")]

  provisioner "local-exec" {
    command = <<-EOT
      kubectl --context ${local.kubecontext} -n ${var.namespace} apply -f ${local.repo_root}/deploy/local/mariadb.yaml
      kubectl --context ${local.kubecontext} -n ${var.namespace} rollout status statefulset/mariadb --timeout=300s
    EOT
  }
}

resource "terraform_data" "image" {
  count            = var.build_image ? 1 : 0
  triggers_replace = [kind_cluster.this.id, local.image]

  provisioner "local-exec" {
    command = <<-EOT
      docker build -q -t ${local.image} ${local.repo_root}
      kind load docker-image ${local.image} --name ${var.cluster_name}
    EOT
  }
}

resource "helm_release" "posts_api" {
  name      = "posts-api"
  namespace = kubernetes_namespace_v1.app.metadata[0].name
  chart     = "${local.repo_root}/charts/posts-api"
  values    = [file("${local.repo_root}/charts/posts-api/values-local.yaml")]
  set = [
    { name = "image.repository", value = var.image_repository },
    { name = "image.tag", value = var.image_tag },
    { name = "image.pullPolicy", value = var.build_image ? "Never" : "IfNotPresent" },
  ]
  wait    = true
  timeout = 300

  depends_on = [
    helm_release.metrics_server,
    terraform_data.gateway,
    terraform_data.mariadb,
    terraform_data.image,
  ]
}
