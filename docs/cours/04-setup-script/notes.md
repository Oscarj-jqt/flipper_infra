# 04 — Script de setup automatique

## Pourquoi un script ?

On a plusieurs personnes sur le projet. Sans script, chaque dev devait :
1. Lire le README
2. Installer Docker, Terraform, kubectl, Kind manuellement
3. Lancer une dizaine de commandes dans le bon ordre

Un oubli ou une mauvaise version et ça ne démarrait pas. Le script règle ça.

---

## Ce qu'on a appris

### set -euo pipefail

Toujours mettre ça en haut d'un script bash sérieux :

```bash
set -euo pipefail
```

- `-e` : arrête le script dès qu'une commande échoue (sinon il continue silencieusement)
- `-u` : erreur si une variable non définie est utilisée
- `-o pipefail` : si une commande dans un pipe échoue, le pipe entier échoue

Sans ça, un script peut planter en silence et continuer à s'exécuter dans un état cassé.

### Détection de l'OS

```bash
uname -s  # retourne "Darwin" (macOS) ou "Linux"
```

Pour WSL2 (Windows avec Linux), `uname -s` retourne `Linux`. On détecte WSL2 en cherchant "microsoft" dans `/proc/version`.

Pour la distro Linux :
```bash
. /etc/os-release  # charge les variables ID, NAME, VERSION_ID...
echo $ID           # ubuntu, debian, fedora, arch...
```

### imagePullPolicy: Never

La galère qu'on a eue : quand on charge une image dans Kind avec `kind load`, Kubernetes essaie quand même de la télécharger sur internet si `imagePullPolicy` n'est pas `Never`. Résultat : `ErrImagePull` alors que l'image est bien là.

**Règle :** toute image locale dans Kind = `imagePullPolicy: Never`

### Idempotence

Le script est idempotent : on peut le relancer plusieurs fois sans casser quoi que ce soit. Chaque étape vérifie si c'est déjà fait avant d'agir :

```bash
if kind get clusters | grep -q "flipper-local"; then
  # déjà là, on passe
fi
```

C'est important pour un script partagé en équipe.

### Windows → WSL2 obligatoire

Kind + Docker sur Windows natif (sans WSL2) est trop instable. On a choisi de bloquer les environnements Windows natifs (Git Bash, Cygwin) et de demander WSL2. Le script détecte `MINGW*` / `MSYS*` et affiche un message d'erreur clair.

---

## Commandes utiles pour déboguer

```bash
# Voir tous les pods (y compris les crashés)
kubectl get pods -n flipper

# Logs d'un pod
kubectl logs <nom-du-pod> -n flipper

# Décrire un pod pour voir les events d'erreur
kubectl describe pod <nom-du-pod> -n flipper

# Vérifier que Kind a bien chargé l'image
docker exec flipper-local-worker crictl images | grep flipper
```
