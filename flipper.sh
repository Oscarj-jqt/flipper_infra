#!/usr/bin/env bash
# =============================================================================
# flipper.sh — wrapper user-facing pour la stack Flipper en mode containerisé
# =============================================================================
# Sous-commandes :
#   ./flipper.sh up       → build image + démarre tout (cluster, manifests, builds, port-forwards)
#   ./flipper.sh down     → teardown complet (cluster Kind + container outillage)
#   ./flipper.sh status   → état des pods + port-forwards
#   ./flipper.sh logs     → logs du container outillage
#   ./flipper.sh shell    → ouvre un shell dans le container outillage
#
# Variables d'environnement (optionnelles, à définir AVANT `up`) :
#   FLIPPER_BACKEND_PATH    chemin absolu vers le repo Flipper_back
#   FLIPPER_FRONTEND_PATH   chemin absolu vers le repo Flipper_front
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

CONTAINER="flipper-setup"
KIND_CLUSTER="flipper-local"

# Couleurs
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

# -----------------------------------------------------------------------------
# Prerequisites check
# -----------------------------------------------------------------------------
check_docker() {
  if ! command -v docker &>/dev/null; then
    log_error "Docker n'est pas installé. Installe Docker Desktop (Mac/Win) ou docker-ce (Linux)."
  fi
  if ! docker info &>/dev/null; then
    log_error "Docker daemon ne répond pas. Lance Docker Desktop (Mac/Win) ou 'sudo systemctl start docker' (Linux)."
  fi
  if ! docker compose version &>/dev/null; then
    log_error "Docker Compose v2 non disponible. Mets à jour Docker Desktop ou installe docker-compose-plugin."
  fi
}

# -----------------------------------------------------------------------------
# Sub-commands
# -----------------------------------------------------------------------------
cmd_up() {
  check_docker

  if [[ -z "${FLIPPER_BACKEND_PATH:-}" ]]; then
    log_warn "FLIPPER_BACKEND_PATH non défini → build backend skippé (pod en ErrImagePull)"
  else
    log_info "Backend monté depuis : $FLIPPER_BACKEND_PATH"
  fi
  if [[ -z "${FLIPPER_FRONTEND_PATH:-}" ]]; then
    log_warn "FLIPPER_FRONTEND_PATH non défini → builds fronts skippés"
  else
    log_info "Frontend monté depuis : $FLIPPER_FRONTEND_PATH"
  fi

  log_info "Build de l'image outillage flipper-setup:dev (au besoin)..."
  docker compose build flipper-setup

  log_info "Démarrage du container outillage..."
  docker compose up -d flipper-setup

  log_info "Lancement de setup.sh dev dans le container..."
  docker compose exec flipper-setup ./scripts/setup.sh dev --yes

  log_success "Stack Flipper démarrée"
  echo ""
  echo -e "  Playfield  : ${BOLD}http://localhost:8081${NC}"
  echo -e "  Backglass  : ${BOLD}http://localhost:8082${NC}"
  echo -e "  DMD        : ${BOLD}http://localhost:8083${NC}"
  echo -e "  API        : ${BOLD}http://localhost:8080/api${NC}"
  echo -e "  phpMyAdmin : ${BOLD}http://localhost:8080/phpmyadmin/${NC}"
  echo ""
  echo -e "  Logs       : ${BOLD}./flipper.sh logs${NC}"
  echo -e "  Status     : ${BOLD}./flipper.sh status${NC}"
  echo -e "  Teardown   : ${BOLD}./flipper.sh down${NC}"
}

cmd_down() {
  check_docker

  log_info "Suppression du cluster Kind '$KIND_CLUSTER'..."
  if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER}$"; then
    # Le container outillage existe → on lui demande de faire le destroy proprement
    docker compose exec -T flipper-setup bash -c "
      kind delete cluster --name $KIND_CLUSTER 2>/dev/null || true
      terraform -chdir=terraform state rm kind_cluster.flipper 2>/dev/null || true
      rm -f /tmp/flipper-pf*.log
    " || true
  else
    # Fallback : utiliser le docker du host directement
    if command -v kind &>/dev/null; then
      kind delete cluster --name "$KIND_CLUSTER" 2>/dev/null || true
    else
      log_warn "kind pas installé sur le host — cluster Kind peut subsister. Faut docker rm les containers manuellement si besoin."
    fi
  fi

  log_info "Arrêt et suppression du container outillage..."
  docker compose down -v --remove-orphans 2>/dev/null || true

  log_success "Teardown complet"
}

cmd_status() {
  check_docker

  if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER}$"; then
    log_warn "Container '$CONTAINER' pas démarré. Lance d'abord : ./flipper.sh up"
    exit 0
  fi

  echo ""
  log_info "Pods :"
  docker compose exec -T flipper-setup kubectl get pods -n flipper 2>&1 || true

  echo ""
  log_info "Services :"
  docker compose exec -T flipper-setup kubectl get services -n flipper 2>&1 || true

  echo ""
  log_info "Port-forwards (dans le container) :"
  docker compose exec -T flipper-setup bash -c "ps aux | grep 'kubectl port-forward' | grep -v grep || echo '(aucun)'"
}

cmd_logs() {
  docker compose logs -f flipper-setup
}

cmd_shell() {
  docker compose exec flipper-setup bash
}

# -----------------------------------------------------------------------------
# Help
# -----------------------------------------------------------------------------
usage() {
  cat <<EOF
${BOLD}flipper.sh${NC} — wrapper cross-platform pour la stack Flipper

${BOLD}Usage:${NC}
  ./flipper.sh ${BOLD}up${NC}        Démarre la stack (cluster + manifests + builds + port-forwards)
  ./flipper.sh ${BOLD}down${NC}      Teardown complet (cluster Kind + container outillage)
  ./flipper.sh ${BOLD}status${NC}    État des pods et port-forwards
  ./flipper.sh ${BOLD}logs${NC}      Logs du container outillage (suit en temps réel)
  ./flipper.sh ${BOLD}shell${NC}     Ouvre un shell dans le container outillage

${BOLD}Variables d'environnement (optionnelles) :${NC}
  FLIPPER_BACKEND_PATH    chemin absolu vers Flipper_back (pour le build backend)
  FLIPPER_FRONTEND_PATH   chemin absolu vers Flipper_front (pour les builds des 3 fronts)

${BOLD}Exemple :${NC}
  export FLIPPER_BACKEND_PATH=~/hetic/Flipper_back
  export FLIPPER_FRONTEND_PATH=~/hetic/Flipper_front
  ./flipper.sh up
EOF
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
case "${1:-}" in
  up)     cmd_up ;;
  down)   cmd_down ;;
  status) cmd_status ;;
  logs)   cmd_logs ;;
  shell)  cmd_shell ;;
  ""|help|-h|--help) usage ;;
  *)      echo "Commande inconnue : $1" >&2; usage; exit 1 ;;
esac
