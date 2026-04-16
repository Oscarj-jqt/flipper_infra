# Flipper Infra

Infrastructure as Code du projet Flipper (HETIC final project).
Provisionne et déploie tous les services via Terraform + Kubernetes + ArgoCD.

---

## Stack

| Couche | Outil | Rôle |
|---|---|---|
| Cluster | Terraform + Kind | Crée le cluster K8s en local |
| Services | Kubernetes | Déploie backend, frontend, MySQL |
| Routing | Gateway API + Nginx | Expose les services sur `flipper.local` |
| GitOps | ArgoCD | Synchronise le cluster avec ce repo |

---

## Prérequis

- [Docker](https://www.docker.com/)
- [Terraform](https://developer.hashicorp.com/terraform/install)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)

---

## Setup complet

### 1. Créer le cluster Kind

```bash
terraform init
terraform plan
terraform apply
```

### 2. Installer Gateway API (CRDs)

```bash
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml
```

### 3. Installer Nginx Gateway Fabric (contrôleur)

```bash
kubectl apply -f https://raw.githubusercontent.com/nginxinc/nginx-gateway-fabric/v1.4.0/deploy/default/deploy.yaml
```

Vérifier que le contrôleur tourne :

```bash
kubectl get pods -n nginx-gateway
```

### 4. Créer le secret (à partir de l'exemple)

```bash
cp k8s/secret.yaml.example k8s/secret.yaml
# Remplir les valeurs dans k8s/secret.yaml
kubectl apply -f k8s/secret.yaml
```

### 5. Déployer les manifests Kubernetes

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/gateway.yaml
kubectl apply -f k8s/httproute.yaml
```

### 6. Vérifier le déploiement

```bash
kubectl get all -n flipper
kubectl get gateway -n flipper
kubectl get httproute -n flipper
```

### 7. Accéder à l'application

Ajouter `flipper.local` dans `/etc/hosts` :

```bash
echo "127.0.0.1 flipper.local" | sudo tee -a /etc/hosts
```

Puis ouvrir `http://flipper.local` dans le navigateur.

---

## Structure

```
terraform/          → Provisioning du cluster K8s (Kind local)
k8s/
  ├── namespace.yaml
  ├── configmap.yaml
  ├── secret.yaml.example
  ├── deployment.yaml
  ├── service.yaml
  ├── gateway.yaml       → GatewayClass + Gateway (remplace Ingress)
  └── httproute.yaml     → Règles de routing HTTP
argocd/             → Configuration ArgoCD (GitOps)
.github/workflows/  → CI + update submodule
```

---

## Teardown

```bash
terraform destroy
```
