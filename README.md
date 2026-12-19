# Grafana en Kubernetes con Deployment y ReplicaSet

Tarea individual: Configuración de clúster (Docker Swarm / Kubernetes) – P2  
Autor: Mateo Sotomayor – Ingeniería de Software, UDLA

Despliegue de **Grafana** (plataforma de visualización y monitoreo) en un clúster local de **minikube**,
aplicando los objetos **Deployment** y **ReplicaSet**, y exponiendo la plataforma con un **Service NodePort**.

## Estructura

```
k8s/
├── 00-namespace.yaml       # Namespace "grafana"
├── 01-secret.yaml          # Usuario/contraseña del admin
├── 02-configmap.yaml       # Fuente de datos TestData provisionada
├── 03-deployment.yaml      # Deployment con 3 réplicas + RollingUpdate
├── 04-service.yaml         # Service NodePort (puerto 30030)
└── demo-replicaset.yaml    # ReplicaSet independiente (demostración)
```

## Requisitos

- Docker Desktop
- minikube y kubectl

## Ejecución automática

En Windows, doble clic en `EJECUTAR.bat`: despliega todo y ejecuta las pruebas paso a paso.

## Despliegue manual

```powershell
minikube start --driver=docker
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/01-secret.yaml -f k8s/02-configmap.yaml -f k8s/03-deployment.yaml -f k8s/04-service.yaml
kubectl get all -n grafana
```

## Acceso a Grafana

```powershell
minikube service grafana -n grafana --url
```

Abrir la URL que aparece (dejar la terminal abierta). Alternativa:
`kubectl port-forward svc/grafana 3000:80 -n grafana` y abrir http://localhost:3000

Usuario: `admin` · Contraseña: `udla2026`

## Pruebas de Deployment y ReplicaSet

```powershell
# Ver el ReplicaSet que creó el Deployment
kubectl get deployment,rs,pods -n grafana -o wide

# Autorreparación: borrar un pod y ver cómo el ReplicaSet crea otro
kubectl delete pod <nombre-de-un-pod> -n grafana
kubectl get pods -n grafana -w

# Escalado
kubectl scale deployment grafana --replicas=5 -n grafana
kubectl scale deployment grafana --replicas=3 -n grafana

# Actualización sin caída (rolling update) a una nueva versión
kubectl set image deployment/grafana grafana=grafana/grafana:11.4.0 -n grafana
kubectl rollout status deployment/grafana -n grafana
kubectl get rs -n grafana          # aparece un ReplicaSet nuevo y el viejo queda en 0

# Historial y rollback
kubectl rollout history deployment/grafana -n grafana
kubectl rollout undo deployment/grafana -n grafana

# ReplicaSet independiente
kubectl apply -f k8s/demo-replicaset.yaml
kubectl get rs grafana-rs -n grafana
```

## Limpieza

```powershell
kubectl delete namespace grafana
```

## Usos de Grafana

- Dashboards de monitoreo de servidores, contenedores y clústeres Kubernetes (con Prometheus).
- Visualización de métricas de negocio desde bases de datos (MySQL, PostgreSQL, etc.).
- Alertas por correo, Slack o Teams cuando una métrica supera un umbral.
- Análisis de logs (con Loki) y trazas para diagnosticar fallos.
