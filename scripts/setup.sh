#!/usr/bin/env bash
# =============================================================================
# Flipper — Script de démarrage local
# =============================================================================
# Usage :
#   ./scripts/setup.sh dev    → images locales (kind load)
#   ./scripts/setup.sh prod   → images GHCR (main)
#
# Prérequis : rien (le script installe tout)
# Plateformes : macOS, Linux (Ubuntu/Debian, Fedora/RHEL, Arch), Windows WSL2
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_ROOT="$(dirname "$INFRA_DIR")"

# -----------------------------------------------------------------------------
# Couleurs
# -----------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

log_info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $*"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }
log_step()    { echo -e "\n${BOLD}==>${NC} $*"; }

# -----------------------------------------------------------------------------
# Arguments
# -----------------------------------------------------------------------------
ENV="${1:-}"
shift || true
AUTO_YES=false

for arg in "$@"; do
  case "$arg" in
    -y|--yes|--non-interactive)
      AUTO_YES=true
      ;;
    *)
      log_error "Option inconnue : $arg"
      ;;
  esac
done

if [[ "${CI:-}" == "true" ]]; then
  AUTO_YES=true
fi

if [[ "$ENV" != "dev" && "$ENV" != "prod" ]]; then
  echo -e "${BOLD}Usage :${NC} $0 <dev|prod> [--yes]"
  echo ""
  echo "  dev   →  images Docker buildées localement (kind load)"
  echo "  prod  →  images depuis GHCR (branche main)"
  echo ""
  echo "  --yes / --non-interactive  →  mode non interactif (idéal CI/évaluation)"
  exit 1
fi

# -----------------------------------------------------------------------------
# Détection de l'OS
# -----------------------------------------------------------------------------
detect_os() {
  OS="unknown"
  DISTRO=""

  case "$(uname -s)" in
    Darwin)
      OS="macos"
      ;;
    Linux)
      # WSL2 ?
      if grep -qi microsoft /proc/version 2>/dev/null; then
        OS="wsl"
      else
        OS="linux"
      fi
      # Détection de la distro Linux
      if [ -f /etc/os-release ]; then
        . /etc/os-release
        DISTRO="${ID:-unknown}"
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      log_error "Windows natif non supporté. Utilise WSL2 : https://docs.microsoft.com/fr-fr/windows/wsl/install"
      ;;
    *)
      log_error "Système d'exploitation non reconnu : $(uname -s)"
      ;;
  esac

  log_info "OS détecté : ${OS} ${DISTRO:+(${DISTRO})}"
}

# -----------------------------------------------------------------------------
# Installation des outils
# -----------------------------------------------------------------------------
check_xcode_clt() {
  if ! xcode-select -p &>/dev/null; then
    log_error "Xcode Command Line Tools manquants.
  Lance cette commande puis relance le script :
  ${BOLD}xcode-select --install${NC}"
  fi
  log_success "Xcode Command Line Tools présents"
}

install_homebrew() {
  if ! command -v brew &>/dev/null; then
    log_info "Installation de Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
}

install_tool_macos() {
  local tool=$1
  local brew_pkg=${2:-$1}
  if ! command -v "$tool" &>/dev/null; then
    log_info "Installation de $tool via Homebrew..."
    brew install "$brew_pkg"
  else
    log_success "$tool déjà installé ($(command -v "$tool"))"
  fi
}

install_tool_apt() {
  local tool=$1
  local pkg=${2:-$1}
  if ! command -v "$tool" &>/dev/null; then
    log_info "Installation de $tool via apt..."
    sudo apt-get update -qq && sudo apt-get install -y "$pkg"
  else
    log_success "$tool déjà installé"
  fi
}

install_terraform_linux() {
  if command -v terraform &>/dev/null; then
    log_success "terraform déjà installé"
    return
  fi
  log_info "Installation de Terraform..."
  local TF_VERSION="1.9.0"
  local ARCH
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64)  ARCH="amd64" ;;
    aarch64) ARCH="arm64" ;;
    *)       log_error "Architecture non supportée : $ARCH" ;;
  esac
  curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_${ARCH}.zip" -o /tmp/terraform.zip
  unzip -o /tmp/terraform.zip -d /tmp
  sudo mv /tmp/terraform /usr/local/bin/terraform
  rm /tmp/terraform.zip
}

install_kind_linux() {
  if command -v kind &>/dev/null; then
    log_success "kind déjà installé"
    return
  fi
  log_info "Installation de Kind..."
  local ARCH
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64)  ARCH="amd64" ;;
    aarch64) ARCH="arm64" ;;
  esac
  curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/v0.24.0/kind-linux-${ARCH}"
  chmod +x /tmp/kind
  sudo mv /tmp/kind /usr/local/bin/kind
}

install_kubectl_linux() {
  if command -v kubectl &>/dev/null; then
    log_success "kubectl déjà installé"
    return
  fi
  log_info "Installation de kubectl..."
  local ARCH
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64)  ARCH="amd64" ;;
    aarch64) ARCH="arm64" ;;
  esac
  local K8S_VERSION
  K8S_VERSION=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
  curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${K8S_VERSION}/bin/linux/${ARCH}/kubectl"
  chmod +x /tmp/kubectl
  sudo mv /tmp/kubectl /usr/local/bin/kubectl
}

install_prerequisites() {
  log_step "Vérification et installation des prérequis"

  case "$OS" in
    macos)
      check_xcode_clt
      install_homebrew
      install_tool_macos "docker"  "docker"
      # Terraform via le tap officiel HashiCorp (migré depuis homebrew/cask)
      if ! command -v terraform &>/dev/null; then
        log_info "Installation de terraform via HashiCorp tap..."
        brew tap hashicorp/tap
        brew install hashicorp/tap/terraform
      else
        log_success "terraform déjà installé ($(command -v terraform))"
      fi
      install_tool_macos "kubectl" "kubernetes-cli"
      install_tool_macos "kind"    "kind"
      ;;
    linux|wsl)
      case "${DISTRO:-}" in
        ubuntu|debian|linuxmint|pop)
          install_tool_apt "curl"
          install_tool_apt "unzip"
          # Docker
          if ! command -v docker &>/dev/null; then
            log_info "Installation de Docker..."
            curl -fsSL https://get.docker.com | sudo sh
            sudo usermod -aG docker "$USER"
            log_warn "Docker installé. Reconnecte-toi pour que les permissions soient actives (ou utilise 'newgrp docker')."
          else
            log_success "docker déjà installé"
          fi
          install_terraform_linux
          install_kubectl_linux
          install_kind_linux
          ;;
        fedora|rhel|centos|rocky|almalinux)
          sudo dnf install -y curl unzip
          if ! command -v docker &>/dev/null; then
            log_info "Installation de Docker..."
            sudo dnf install -y docker
            sudo systemctl enable --now docker
            sudo usermod -aG docker "$USER"
          else
            log_success "docker déjà installé"
          fi
          install_terraform_linux
          install_kubectl_linux
          install_kind_linux
          ;;
        arch|manjaro|endeavouros)
          if ! command -v docker &>/dev/null; then
            sudo pacman -Sy --noconfirm docker
            sudo systemctl enable --now docker
            sudo usermod -aG docker "$USER"
          else
            log_success "docker déjà installé"
          fi
          if ! command -v terraform &>/dev/null; then sudo pacman -Sy --noconfirm terraform; else log_success "terraform déjà installé"; fi
          if ! command -v kubectl &>/dev/null; then sudo pacman -Sy --noconfirm kubectl; else log_success "kubectl déjà installé"; fi
          if ! command -v kind &>/dev/null; then sudo pacman -Sy --noconfirm kind; else log_success "kind déjà installé"; fi
          ;;
        *)
          log_warn "Distro '${DISTRO}' non reconnue. Tentative avec les binaires directs..."
          install_terraform_linux
          install_kubectl_linux
          install_kind_linux
          if ! command -v docker &>/dev/null; then
            log_info "Installation de Docker via get.docker.com..."
            curl -fsSL https://get.docker.com | sudo sh
          fi
          ;;
      esac
      ;;
  esac

  # Vérification Docker actif
  log_info "Vérification que Docker daemon répond..."
  if ! docker info &>/dev/null; then
    log_error "Docker n'est pas démarré. Lance Docker Desktop (Mac) ou 'sudo systemctl start docker' (Linux)."
  fi
  log_success "Tous les prérequis sont installés"
}

# -----------------------------------------------------------------------------
# Cluster Kind via Terraform
# -----------------------------------------------------------------------------
setup_cluster() {
  log_step "Création du cluster Kind (Terraform)"

  # Vérifier si le cluster existe déjà
  log_info "Vérification des clusters Kind existants..."
  if kind get clusters 2>/dev/null | grep -q "flipper-local"; then
    log_success "Cluster 'flipper-local' déjà existant, on passe."
    return
  fi
  log_info "Aucun cluster existant, création en cours..."

  pushd "${INFRA_DIR}/terraform" > /dev/null
  log_info "Etape 1/3 : terraform init (téléchargement des providers, peut prendre 1-2 min)..."
  terraform init -upgrade
  log_info "Etape 1/3 : terraform init terminé."

  log_info "Etape 2/3 : terraform plan (preview des changements)..."
  terraform plan
  log_info "Etape 2/3 : terraform plan terminé."

  log_info "Etape 3/3 : terraform apply (création du cluster Kind, peut prendre 2-3 min)..."
  terraform apply -auto-approve
  log_info "Etape 3/3 : terraform apply terminé."
  popd > /dev/null

  log_success "Cluster Kind créé"
}

# -----------------------------------------------------------------------------
# Configuration réseau (uniquement quand setup.sh tourne dans un container)
# -----------------------------------------------------------------------------
# Quand setup.sh tourne dans le container outillage (flipper-setup), kubectl
# ne peut pas joindre l'API server du cluster Kind via 127.0.0.1 (qui pointe
# vers le container, pas vers le host). On résout ça en :
#   1. Attachant le container outillage au réseau Docker "kind" créé par Kind
#   2. Utilisant le kubeconfig "internal" qui pointe vers le hostname du
#      container control-plane (résolu via le DNS du réseau "kind")
# -----------------------------------------------------------------------------
configure_container_network() {
  # Skip si on n'est pas dans un container Docker
  if [[ ! -f /.dockerenv ]]; then
    return
  fi

  log_step "Configuration réseau pour mode containerisé"

  local self_name
  self_name="$(hostname)"

  log_info "Attache du container '$self_name' au réseau Docker 'kind'..."
  docker network connect kind "$self_name" 2>/dev/null \
    && log_success "Container attaché au réseau 'kind'" \
    || log_info "Container déjà sur le réseau 'kind' (ou kind absent)"

  log_info "Récupération du kubeconfig internal de Kind..."
  mkdir -p "$HOME/.kube"
  kind get kubeconfig --internal --name flipper-local > "$HOME/.kube/config"
  chmod 600 "$HOME/.kube/config"
  log_success "Kubeconfig configuré → kubectl peut parler au cluster"
}

# -----------------------------------------------------------------------------
# Gateway API
# -----------------------------------------------------------------------------
setup_gateway() {
  log_step "Installation Gateway API + Nginx Gateway Fabric"

  # Gateway API CRDs
  log_info "Vérification des CRDs Gateway API..."
  if kubectl get crd gateways.gateway.networking.k8s.io &>/dev/null; then
    log_success "Gateway API CRDs déjà installés"
  else
    log_info "Installation des CRDs Gateway API..."
    kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml
    log_info "CRDs Gateway API appliqués."
  fi

  # Nginx Gateway Fabric
  log_info "Vérification de Nginx Gateway Fabric..."
  if kubectl get pods -n nginx-gateway 2>/dev/null | grep -q "Running"; then
    log_success "Nginx Gateway Fabric déjà en cours d'exécution"
  else
    log_info "Installation de Nginx Gateway Fabric..."
    log_info "  CRDs Nginx Gateway..."
    kubectl apply --server-side -f https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v2.5.1/deploy/crds.yaml
    log_info "  Déploiement Nginx Gateway..."
    kubectl apply -f https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v2.5.1/deploy/default/deploy.yaml
    log_info "Attente du démarrage de Nginx Gateway (timeout 90s)..."
    kubectl wait --namespace nginx-gateway \
      --for=condition=ready pod \
      --selector=app.kubernetes.io/name=nginx-gateway \
      --timeout=180s
    log_info "Nginx Gateway Fabric prêt."
  fi

  log_success "Gateway API opérationnelle"
}

# -----------------------------------------------------------------------------
# Secret
# -----------------------------------------------------------------------------
setup_secret() {
  log_step "Configuration du secret Kubernetes"

  SECRET_FILE="${INFRA_DIR}/k8s/base/secret.yaml"
  EXAMPLE_FILE="${INFRA_DIR}/k8s/base/secret.yaml.example"

  # S'assurer que le namespace existe avant d'appliquer le secret
  log_info "Création du namespace flipper si nécessaire..."
  kubectl apply -f "${INFRA_DIR}/k8s/base/namespace.yaml"

  if kubectl get secret flipper-secret -n flipper &>/dev/null; then
    log_success "Secret 'flipper-secret' déjà présent dans le cluster"
    return
  fi

  if [ ! -f "$SECRET_FILE" ]; then
    log_warn "Fichier $SECRET_FILE introuvable."
    if [ ! -f "$EXAMPLE_FILE" ]; then
      log_error "Fichier exemple introuvable : $EXAMPLE_FILE"
    fi

    if [[ "$AUTO_YES" == "true" ]]; then
      cp "$EXAMPLE_FILE" "$SECRET_FILE"
      log_warn "Mode non interactif : secret.yaml généré depuis secret.yaml.example (valeurs de démo)."
    else
      echo ""
      echo -e "  Copie l'exemple et remplis les valeurs :"
      echo -e "  ${BOLD}cp $EXAMPLE_FILE $SECRET_FILE${NC}"
      echo -e "  ${BOLD}# Edite $SECRET_FILE avec tes vraies valeurs (base64)${NC}"
      echo ""
      echo -e "  Astuce pour encoder en base64 :"
      echo -e "  ${BOLD}echo -n 'monpassword' | base64${NC}"
      echo ""
      read -r -p "  Appuie sur Entrée une fois le fichier créé..." _
    fi
  fi

  kubectl apply -f "$SECRET_FILE"
  log_success "Secret appliqué"
}

# -----------------------------------------------------------------------------
# Build + kind load des images locales (dev uniquement)
# -----------------------------------------------------------------------------
load_dev_images() {
  if [[ "$ENV" != "dev" ]]; then
    return
  fi

  log_step "Build et chargement des images locales dans Kind"

  echo ""
  echo -e "  ${YELLOW}Sur WSL2 Windows : utilise /mnt/c/Users/toi/Flipper_back si besoin.${NC}"
  echo ""

  # Auto-détection du backend (override possible via FLIPPER_BACKEND_PATH)
  BACKEND_PATH="${FLIPPER_BACKEND_PATH:-}"
  if [[ -n "$BACKEND_PATH" ]]; then
    log_info "Backend (override env FLIPPER_BACKEND_PATH) : $BACKEND_PATH"
  else
    for candidate in \
      "$PROJECT_ROOT/back" \
      "$PROJECT_ROOT/backend" \
      "$PROJECT_ROOT/../Flipper_back" \
      "$PROJECT_ROOT/../flipper-back" \
      "$PROJECT_ROOT/../flipper_back" \
      "$PROJECT_ROOT/../backend"; do
      if [[ -f "$candidate/Dockerfile" ]]; then
        candidate="$(cd "$candidate" && pwd)"
        if [[ "$AUTO_YES" == "true" ]]; then
          log_info "Backend auto-détecté : $candidate"
          BACKEND_PATH="$candidate"
        else
          echo -e "  Backend trouvé : ${GREEN}$candidate${NC}"
          read -r -p "  Utiliser ce dossier ? [O/n] : " confirm
          if [[ "$confirm" != "n" && "$confirm" != "N" ]]; then
            BACKEND_PATH="$candidate"
          fi
        fi
        break
      fi
    done
    if [[ -z "$BACKEND_PATH" ]]; then
      if [[ "$AUTO_YES" == "true" ]]; then
        log_warn "Aucun backend auto-détecté — backend skippé. (override possible via FLIPPER_BACKEND_PATH)"
      else
        read -r -p "  Chemin vers le repo backend  (laisser vide pour skipper) : " BACKEND_PATH
      fi
    fi
  fi

  # Auto-détection du frontend (override possible via FLIPPER_FRONTEND_PATH)
  # Flipper_front : Dockerfile unique + ARG APP + nginx/{playfield,backglass,dmd}.conf
  FRONTEND_PATH="${FLIPPER_FRONTEND_PATH:-}"
  if [[ -n "$FRONTEND_PATH" ]]; then
    log_info "Frontend (override env FLIPPER_FRONTEND_PATH) : $FRONTEND_PATH"
  else
    for candidate in \
      "$PROJECT_ROOT/front" \
      "$PROJECT_ROOT/frontend" \
      "$PROJECT_ROOT/../Flipper_front" \
      "$PROJECT_ROOT/../flipper-front" \
      "$PROJECT_ROOT/../flipper_front" \
      "$PROJECT_ROOT/../frontend"; do
      # Critère : Dockerfile à la racine + au moins une des 3 confs nginx
      if [[ -f "$candidate/Dockerfile" ]] && { [[ -f "$candidate/nginx/playfield.conf" ]] || [[ -f "$candidate/nginx/backglass.conf" ]] || [[ -f "$candidate/nginx/dmd.conf" ]]; }; then
        candidate="$(cd "$candidate" && pwd)"
        if [[ "$AUTO_YES" == "true" ]]; then
          log_info "Frontend auto-détecté : $candidate (Dockerfile unique + ARG APP)"
          FRONTEND_PATH="$candidate"
        else
          echo -e "  Frontend trouvé : ${GREEN}$candidate${NC}"
          read -r -p "  Utiliser ce dossier ? [O/n] : " confirm
          if [[ "$confirm" != "n" && "$confirm" != "N" ]]; then
            FRONTEND_PATH="$candidate"
          fi
        fi
        break
      fi
    done
    if [[ -z "$FRONTEND_PATH" ]]; then
      if [[ "$AUTO_YES" == "true" ]]; then
        log_warn "Aucun frontend auto-détecté — frontends skippés. (override possible via FLIPPER_FRONTEND_PATH)"
      else
        read -r -p "  Chemin vers le repo frontend (laisser vide pour skipper) : " FRONTEND_PATH
      fi
    fi
  fi

  # Backend
  if [[ -n "$BACKEND_PATH" ]]; then
    if [[ ! -d "$BACKEND_PATH" ]]; then
      log_warn "Dossier backend introuvable : $BACKEND_PATH — skippé"
    else
      log_info "Build de l'image backend..."
      docker build -t flipper-backend:dev "$BACKEND_PATH"
      log_info "Chargement de flipper-backend:dev dans Kind..."
      kind load docker-image flipper-backend:dev --name flipper-local
      log_success "Image backend chargée"
    fi
  else
    log_warn "Backend skippé — le pod backend restera en ErrImageNeverPull"
  fi

  # Frontend : 3 builds avec le même Dockerfile + ARG APP différent
  if [[ -n "$FRONTEND_PATH" ]]; then
    if [[ ! -d "$FRONTEND_PATH" ]]; then
      log_warn "Dossier frontend introuvable : $FRONTEND_PATH — skippé"
    else
      for app in playfield backglass dmd; do
        if [[ ! -f "$FRONTEND_PATH/nginx/$app.conf" ]]; then
          log_warn "Conf nginx '$app.conf' absente dans $FRONTEND_PATH/nginx/ — '$app' skippé"
          continue
        fi
        log_info "Build de l'image flipper-front-$app (ARG APP=$app)..."
        docker build --build-arg "APP=$app" -t "flipper-front-$app:dev" "$FRONTEND_PATH"
        log_info "Chargement de flipper-front-$app:dev dans Kind..."
        kind load docker-image "flipper-front-$app:dev" --name flipper-local
        log_success "Image flipper-front-$app chargée"
      done
    fi
  else
    log_warn "Frontend skippé — les pods frontend-* resteront en ErrImageNeverPull"
  fi

  # Restart des pods pour prendre les nouvelles images
  if [[ -n "$BACKEND_PATH" || -n "$FRONTEND_PATH" ]]; then
    log_info "Redémarrage des pods pour prendre les nouvelles images..."
    [[ -n "$BACKEND_PATH" ]] && kubectl rollout restart deployment/backend -n flipper 2>/dev/null || true
    if [[ -n "$FRONTEND_PATH" ]]; then
      for app in playfield backglass dmd; do
        kubectl rollout restart "deployment/frontend-$app" -n flipper 2>/dev/null || true
      done
    fi
  fi
}

# -----------------------------------------------------------------------------
# Déploiement des manifests
# -----------------------------------------------------------------------------
deploy_manifests() {
  log_step "Déploiement des manifests Kubernetes (overlay: ${ENV})"

  log_info "Application de k8s/overlays/${ENV}..."
  kubectl apply -k "${INFRA_DIR}/k8s/overlays/${ENV}"
  log_success "Manifests appliqués (overlay: ${ENV})"
}

# -----------------------------------------------------------------------------
# Attente MySQL (peut prendre 60-90s la première fois — initialisation DB)
# -----------------------------------------------------------------------------
wait_for_mysql() {
  log_step "Attente de MySQL (initialisation, peut prendre 1-2 min la 1re fois)"

  log_info "Attente que le pod MySQL existe..."
  local retries=0
  until kubectl get pod -n flipper -l app=mysql 2>/dev/null | grep -q mysql; do
    sleep 2
    retries=$((retries + 1))
    if [[ $retries -ge 30 ]]; then
      log_error "Timeout : aucun pod MySQL trouvé après 60s. Vérifie 'kubectl get pods -n flipper'."
    fi
  done

  log_info "Attente que MySQL soit prêt (readinessProbe)..."
  kubectl wait --namespace flipper \
    --for=condition=ready pod \
    --selector=app=mysql \
    --timeout=180s

  log_success "MySQL prêt sur mysql-service:3306"
}

# -----------------------------------------------------------------------------
# NodePort fixe pour la Gateway (port 80 via extraPortMappings Kind)
# -----------------------------------------------------------------------------
patch_gateway_nodeport() {
  log_step "Configuration du NodePort 32080 sur flipper-gateway-nginx"

  log_info "Attente que le service flipper-gateway-nginx existe..."
  local retries=0
  until kubectl get svc flipper-gateway-nginx -n flipper &>/dev/null; do
    sleep 2
    retries=$((retries + 1))
    if [[ $retries -ge 30 ]]; then
      log_error "Timeout : service flipper-gateway-nginx introuvable après 60s"
    fi
  done

  local current_nodeport
  current_nodeport=$(kubectl get svc flipper-gateway-nginx -n flipper -o jsonpath='{.spec.ports[0].nodePort}')
  if [[ "$current_nodeport" == "32080" ]]; then
    log_success "NodePort 32080 déjà configuré"
    return
  fi

  log_info "Patch du service flipper-gateway-nginx → nodePort 32080..."
  kubectl patch svc flipper-gateway-nginx -n flipper \
    --type='json' \
    -p='[{"op":"replace","path":"/spec/ports/0/nodePort","value":32080}]'
  log_success "NodePort 32080 configuré — http://flipper.local opérationnel"
}

# -----------------------------------------------------------------------------
# Port-forward en arrière-plan (Mac / WSL2 / Linux)
# 4 port-forwards :
#   - 8080 → Gateway (API backend + phpMyAdmin)
#   - 8081 → frontend-playfield-svc
#   - 8082 → frontend-backglass-svc
#   - 8083 → frontend-dmd-svc
# -----------------------------------------------------------------------------
setup_port_forward() {
  log_step "Port-forwards des services Flipper (8080, 8081, 8082, 8083)"

  # Tuer tous les anciens kubectl port-forward de Flipper (jamais Docker Desktop)
  pkill -f "kubectl port-forward.*-n flipper" 2>/dev/null || true
  sleep 1

  # En mode containerisé, on bind sur 0.0.0.0 pour que les ports soient
  # accessibles depuis le host via les ports publiés par docker-compose.
  local pf_addr_args=()
  if [[ -f /.dockerenv ]]; then
    pf_addr_args=(--address 0.0.0.0)
    log_info "Mode containerisé détecté → port-forwards bind sur 0.0.0.0"
  fi

  # 1. Gateway nginx → 8080 (backend API + phpMyAdmin via HTTPRoute)
  log_info "Attente que le pod flipper-gateway-nginx soit prêt..."
  kubectl wait --namespace flipper \
    --for=condition=ready pod \
    --selector=app.kubernetes.io/instance=flipper-gateway \
    --timeout=120s 2>/dev/null || true

  log_info "Port-forward Gateway → localhost:8080..."
  nohup kubectl port-forward "${pf_addr_args[@]}" svc/flipper-gateway-nginx 8080:80 -n flipper > /tmp/flipper-pf-gateway.log 2>&1 &
  disown

  # 2. Les 3 fronts (chacun sur son port dédié)
  for entry in playfield:8081 backglass:8082 dmd:8083; do
    name="${entry%:*}"
    port="${entry#*:}"

    log_info "Attente que le pod frontend-$name soit prêt..."
    kubectl wait --namespace flipper \
      --for=condition=ready pod \
      --selector="app=frontend-$name" \
      --timeout=60s 2>/dev/null || log_warn "frontend-$name pas prêt — port-forward lancé quand même"

    log_info "Port-forward frontend-$name → localhost:$port (service écoute sur 8080)..."
    nohup kubectl port-forward "${pf_addr_args[@]}" "svc/frontend-$name-svc" "$port:8080" -n flipper > "/tmp/flipper-pf-$name.log" 2>&1 &
    disown
  done

  sleep 2

  # Vérification finale : les 4 ports sont-ils en écoute ?
  local all_ok=true
  for port in 8080 8081 8082 8083; do
    if lsof -ti :$port -sTCP:LISTEN &>/dev/null 2>/dev/null || ss -tlnp 2>/dev/null | grep -q ":$port "; then
      log_success "Port-forward actif sur :$port"
    else
      log_warn "Port :$port pas encore en écoute — voir /tmp/flipper-pf-*.log"
      all_ok=false
    fi
  done
}

# -----------------------------------------------------------------------------
# Vérification finale
# -----------------------------------------------------------------------------
check_status() {
  log_step "Vérification de l'état du cluster"

  log_info "Attente que tous les pods soient prêts (max 180s)..."
  kubectl wait --namespace flipper \
    --for=condition=ready pod \
    --all \
    --timeout=180s

  echo ""
  log_info "Pods :"
  kubectl get pods -n flipper

  echo ""
  log_info "Services :"
  kubectl get services -n flipper

  echo ""
  log_info "Gateway :"
  kubectl get gateway -n flipper 2>/dev/null || true

  echo ""
  log_success "Stack Flipper démarrée en mode ${BOLD}${ENV}${NC}"
  echo -e "  Playfield  : ${BOLD}http://localhost:8081${NC}"
  echo -e "  Backglass  : ${BOLD}http://localhost:8082${NC}"
  echo -e "  DMD        : ${BOLD}http://localhost:8083${NC}"
  echo -e "  API        : ${BOLD}http://localhost:8080/api${NC}"
  echo -e "  phpMyAdmin : ${BOLD}http://localhost:8080/phpmyadmin/${NC}"
  echo -e "  Logs pf    : ${BOLD}tail -f /tmp/flipper-pf-*.log${NC}"
  echo ""
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
main() {
  echo ""
  echo -e "${BOLD}=============================${NC}"
  echo -e "${BOLD}   Flipper — Setup local     ${NC}"
  echo -e "${BOLD}=============================${NC}"
  echo -e "  Environnement : ${BOLD}${ENV}${NC}"
  if [[ "$AUTO_YES" == "true" ]]; then
    echo -e "  Mode          : ${BOLD}non interactif${NC}"
  fi
  echo ""

  detect_os
  install_prerequisites
  setup_cluster
  configure_container_network
  setup_gateway
  setup_secret
  deploy_manifests
  wait_for_mysql
  patch_gateway_nodeport
  load_dev_images
  setup_port_forward
  check_status
}

main
