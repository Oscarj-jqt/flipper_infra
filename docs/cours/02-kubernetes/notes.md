# Cours 02 — Kubernetes : déployer ses services dans le cluster

## C'est quoi concrètement ?

Kubernetes (K8s) est un orchestrateur de containers.
Tu lui donnes des fichiers YAML qui décrivent **l'état désiré** de ton infra, et Kubernetes fait tout pour maintenir cet état.

Exemple : tu dis "je veux 2 copies de mon backend qui tournent". Si l'une plante, Kubernetes en relance une automatiquement.

---

## Les concepts de base

### Namespace
Un **namespace** est un espace de noms isolé dans le cluster.
C'est comme un dossier qui regroupe toutes les ressources d'un projet.

Sans namespace → tout tombe dans `default`, c'est le bazar avec d'autres projets.
Avec namespace `flipper` → tout ce qui appartient à Flipper est regroupé et isolé.

```
cluster K8s
  ├── namespace: default      (K8s lui-même)
  ├── namespace: kube-system  (composants internes)
  └── namespace: flipper      ← le nôtre
        ├── backend
        └── frontend
```

---

### Pod
Un **Pod** est la plus petite unité dans K8s.
C'est un ou plusieurs containers qui tournent ensemble sur le même nœud.

En pratique, tu ne crées jamais de Pod directement — tu passes par un Deployment.

---

### Deployment
Un **Deployment** dit à K8s :
- Quelle image Docker faire tourner
- Combien de copies (replicas) tu veux
- Quelles variables d'environnement injecter
- Combien de CPU/mémoire allouer

K8s se charge de créer les Pods, les surveiller, et les redémarrer si besoin.

```
Deployment "backend"
  └── ReplicaSet (géré automatiquement)
        ├── Pod backend-1   (container: ghcr.io/fouuuadi/flipper-backend:latest)
        └── Pod backend-2   (container: ghcr.io/fouuuadi/flipper-backend:latest)
```

---

### Service
Les Pods ont des IPs qui changent à chaque redémarrage.
Un **Service** donne une adresse stable pour accéder à un groupe de Pods.

Il y a plusieurs types :
- `ClusterIP` → accessible uniquement à l'intérieur du cluster (par défaut)
- `NodePort` → accessible depuis l'extérieur via un port du nœud
- `LoadBalancer` → crée un load balancer cloud (AWS, GCP...), inutile en local

En local avec Kind, on utilise `ClusterIP` + Ingress pour exposer vers l'extérieur.

```
browser → Ingress → Service "backend" → Pod backend-1
                                      → Pod backend-2
```

---

### Ingress
Un **Ingress** expose des services vers l'extérieur du cluster via HTTP/HTTPS.
C'est lui qui fait le routing : "si l'URL contient `/api`, envoie vers le service backend".

Il faut un **Ingress Controller** dans le cluster pour que ça fonctionne (nginx en général).
Kind peut en installer un automatiquement.

```
http://flipper.local/api   → service: backend (port 8000)
http://flipper.local/      → service: frontend (port 3000)
```

---

### ConfigMap
Un **ConfigMap** stocke des variables de configuration non-sensibles.
Exemple : l'URL de la base de données, le nom de l'environnement, un port.

Les Pods peuvent lire ces valeurs comme des variables d'environnement.

```yaml
DATABASE_HOST: "postgres.flipper.svc.cluster.local"
ENV: "development"
```

---

### Secret
Un **Secret** stocke des données sensibles : passwords, tokens, clés API.
Encodé en base64 dans K8s (pas chiffré par défaut — mais jamais commité dans git).

```yaml
DATABASE_PASSWORD: "c3VwZXJzZWNyZXQ="   ← base64 de "supersecret"
```

**Règle :** les Secrets ne sont JAMAIS commités dans git en clair.
En prod on utilise des outils comme Vault ou Sealed Secrets.

---

## Le flux complet

```
1. Tu écris tes YAML dans k8s/
2. kubectl apply -f k8s/         → K8s lit les fichiers et crée les ressources
3. K8s crée les Pods depuis les images Docker
4. Le Service expose les Pods en interne
5. L'Ingress route le trafic externe vers les bons Services
```

---

## Les commandes à retenir

```bash
# Appliquer tous les manifests
kubectl apply -f k8s/

# Voir les ressources dans le namespace flipper
kubectl get all -n flipper

# Voir les Pods
kubectl get pods -n flipper

# Voir les logs d'un Pod
kubectl logs <nom-du-pod> -n flipper

# Décrire une ressource (debug)
kubectl describe pod <nom-du-pod> -n flipper

# Supprimer toutes les ressources
kubectl delete -f k8s/
```

---

## Ce qui ne doit JAMAIS être commité (.gitignore)

| Fichier | Pourquoi |
|---|---|
| `k8s/secret.yaml` (avec vraies valeurs) | Contient des données sensibles encodées en base64 — facile à décoder |

**Pratique :** on commite un `secret.yaml.example` avec des valeurs factices,
et chaque dev a son vrai `secret.yaml` en local (ignoré par git).

---

## Prochaine étape
→ **Cours 03 — ArgoCD : synchronisation GitOps automatique**
