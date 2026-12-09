# mini-nortelog-k8s

[![CI](https://github.com/2alberto2006-jpg/mini-nortelog-k8s/actions/workflows/ci.yml/badge.svg)](https://github.com/2alberto2006-jpg/mini-nortelog-k8s/actions/workflows/ci.yml)

Versión reducida de los servicios de NorteLog, una empresa de logística ficticia, desplegada en un clúster local de Kubernetes creado con k3d. Incluye una web corporativa, un servicio de seguimiento de envíos, una base de datos PostgreSQL y Adminer, todo accesible desde el navegador a través de Traefik.

> A small Kubernetes lab that deploys the services of NorteLog, a fictional logistics company, on a local k3d cluster.
> It includes an nginx website, a load-balanced tracking service, PostgreSQL with persistent storage and Adminer behind Traefik.
> The whole environment is created from code with a Makefile and tested on every push with GitHub Actions.

## Arquitectura

### Exterior: Windows, WSL y los contenedores de k3d

```mermaid
flowchart LR
    N["Navegador de Windows<br/>*.nortelog.localhost:8080"] --> W["WSL2 con Ubuntu<br/>puerto 8080"]
    W --> LB["k3d-mini-nortelog-serverlb<br/>loadbalancer :80"]
    subgraph D["Docker en WSL: red k3d-mini-nortelog"]
        LB
        S["k3d-mini-nortelog-server-0<br/>plano de control"]
        A0["k3d-mini-nortelog-agent-0"]
        A1["k3d-mini-nortelog-agent-1"]
    end
    LB --> S
    LB --> A0
    LB --> A1
```

### Interior del clúster: namespace mini-nortelog

```mermaid
flowchart TB
    T["Traefik<br/>Ingress de K3s"] --> I["Ingress mini-nortelog"]
    I -->|web.nortelog.localhost| SW["Service web"]
    I -->|envios.nortelog.localhost| SE["Service envios"]
    I -->|adminer.nortelog.localhost| SA["Service adminer"]
    SW --> DW["Deployment web<br/>2 Pods nginx"]
    SE --> DE["Deployment envios<br/>3 Pods whoami"]
    SA --> DA["Deployment adminer<br/>1 Pod"]
    CM["ConfigMap web-html"] -.-> DW
    DA -->|postgres:5432| SP["Service postgres"]
    SP --> DP["Deployment postgres<br/>1 Pod"]
    SEC["Secret postgres-credenciales"] -.-> DP
    DP --> PVC["PVC postgres-datos<br/>1 GiB local-path"]
```

## Tecnologías

| Herramienta | Para qué se usa |
|---|---|
| WSL2 con Ubuntu | Entorno Linux dentro de Windows donde se ejecuta todo |
| Docker | Ejecuta los contenedores que hacen de nodos del clúster |
| k3d | Crea el clúster de K3s en contenedores de Docker a partir de `k3d/cluster.yaml` |
| K3s | Distribución ligera de Kubernetes que corre dentro de cada nodo |
| kubectl y Kustomize | Aplican todos los manifiestos de `k8s/` con `kubectl apply -k` |
| Traefik | Controlador de Ingress que trae K3s; enruta cada nombre de host a su Service |
| nginx | Sirve la web corporativa, con el `index.html` en un ConfigMap |
| traefik/whoami | Simula el seguimiento de envíos y responde con el nombre del Pod |
| PostgreSQL | Base de datos, con los datos en un PVC |
| local-path | StorageClass de K3s que crea los volúmenes en una carpeta del nodo |
| Adminer | Administración de PostgreSQL desde el navegador |
| Make | Automatiza el ciclo de vida: crear, desplegar, probar, parar y borrar |
| GitHub Actions | Valida los YAML y despliega el proyecto en un clúster k3d limpio en cada push |
| yamllint, kubeconform y gitleaks | Revisan la sintaxis YAML, los objetos de Kubernetes y que no haya secretos en Git |

## Requisitos previos

Versiones con las que se ha probado:

| Herramienta | Versión |
|---|---|
| Docker | 29.1.3 |
| k3d | 5.9.0 |
| kubectl | 1.37.3 |
| K3s | v1.35.5-k3s1 (fijado en `k3d/cluster.yaml`) |
| GNU Make | 4.4.1 |

Probado en Windows con WSL2 y Ubuntu. El clúster con todos los servicios usa unos 2 GB de RAM; se recomienda tener al menos 4 GB libres en WSL. El puerto 8080 tiene que estar libre.

## Cómo levantarlo

```bash
git clone https://github.com/2alberto2006-jpg/mini-nortelog-k8s.git
cd mini-nortelog-k8s
cp .env.example .env
make cluster secret deploy test
```

Después, desde el navegador de Windows:

- Web: http://web.nortelog.localhost:8080
- Envíos: http://envios.nortelog.localhost:8080
- Adminer: http://adminer.nortelog.localhost:8080 (servidor `postgres`, usuario, contraseña y base de datos los del `.env`)

Otros objetivos del Makefile:

| Comando | Qué hace |
|---|---|
| `make cluster` | Crea el clúster desde `k3d/cluster.yaml` |
| `make secret` | Crea el Secret de PostgreSQL a partir del `.env` |
| `make deploy` | Aplica `k8s/` con `kubectl apply -k` y espera a que todo esté disponible |
| `make test` | Comprueba que las 3 URLs responden |
| `make images` | Descarga las imágenes y las importa en el clúster con `k3d image import` |
| `make stop` / `make start` | Para y arranca el clúster sin borrarlo, para liberar memoria |
| `make destroy` | Borra el clúster |

El procedimiento completo, con comprobaciones y problemas habituales, está en el [runbook RB-01](runbooks/RB-01-despliegue-desde-cero.md).

![Web de NorteLog desde el navegador de Windows](docs/img/06-navegador-web.png)

## Estructura del repositorio

```
mini-nortelog-k8s/
├── README.md
├── LICENSE
├── .gitignore
├── .env.example
├── .yamllint
├── Makefile
├── k3d/
│   └── cluster.yaml
├── k8s/
│   ├── kustomization.yaml
│   ├── namespace.yaml
│   ├── web/              configmap, deployment y service
│   ├── envios/           deployment y service
│   ├── postgres/         deployment, service y pvc
│   ├── adminer/          deployment y service
│   └── ingress.yaml
├── docs/
│   ├── pruebas.md
│   ├── img/
│   └── adr/
│       └── 001-k3d.md
├── runbooks/
│   └── RB-01-despliegue-desde-cero.md
└── .github/workflows/
    └── ci.yml
```

## Pruebas realizadas

Todas están documentadas con sus comandos y capturas en [docs/pruebas.md](docs/pruebas.md).

| Prueba | Resultado |
|---|---|
| Autorreparación | Al borrar un Pod de la web, el Deployment crea otro al momento |
| Reparto de carga | 30 peticiones a Envíos repartidas 10, 10 y 10 entre los 3 Pods |
| Escalado | Envíos pasa de 3 a 5 réplicas y baja a 2 |
| Actualización y vuelta atrás | whoami v1.11.0 a v1.12.0 y vuelta atrás con `rollout undo` |
| Caída de un nodo | 6 minutos sin servicio porque Traefik estaba en el nodo parado; se recupera solo |
| Persistencia | Los datos sobreviven a borrar el Pod y a `make stop`/`make start`, pero no a `make destroy` |
| Reconstrucción total | 1 minuto y 7 segundos desde cero hasta las 3 URLs funcionando |

La pipeline de GitHub Actions repite el despliegue completo en un clúster limpio en cada push y en cada Pull Request.

![Pipeline en verde](docs/img/11-pipeline-verde.png)

## Limitaciones

Este proyecto es un laboratorio, no un entorno de producción:

- **k3d:** todos los nodos son contenedores en un mismo equipo. Si se cae WSL o Docker, se cae todo el clúster.
- **Un solo server:** el plano de control no tiene alta disponibilidad.
- **local-path:** los datos están en una carpeta dentro del contenedor del nodo. No se replican y se pierden al borrar el clúster.
- **PostgreSQL con una réplica:** si su nodo cae, la base de datos no está disponible hasta que vuelve, porque el volumen está atado a ese nodo. Tampoco hay copias de seguridad.
- **Traefik con una réplica:** la prueba 5 demuestra que es un punto único de fallo.
- **Sin HTTPS:** todo va por HTTP en el puerto 8080.
- **Secret de Kubernetes:** solo está codificado en base64 dentro del clúster, no cifrado.

## Lo que he aprendido

He aprendido a definir un clúster y todos sus servicios como código, de forma que se puede borrar y volver a crear en un minuto. Las pruebas me han enseñado cosas que no esperaba: en la caída del nodo no cayó solo una parte del servicio, sino todo, porque Traefik estaba justo en ese nodo; y la persistencia depende de dónde guarda los datos local-path, que en k3d es dentro del contenedor del nodo. También he tenido que resolver problemas reales, como un puerto ocupado por otro contenedor, un fallo de `k3d image import` con Docker 29 y un permiso que faltaba en la pipeline.

Lo que mejoraría: Traefik con varias réplicas repartidas entre nodos, copias de seguridad de PostgreSQL con `pg_dump`, una carpeta de WSL montada en los nodos para que los datos sobrevivan a `make destroy`, y HTTPS con certificados.

## Autor y licencia

Hecho por Alberto, alumno de 2º de ASIR, en diciembre de 2026.

Proyecto formativo: NorteLog es una empresa ficticia y los datos son de prueba.

Licencia [MIT](LICENSE).
