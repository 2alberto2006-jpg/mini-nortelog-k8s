# Pruebas realizadas

Todas las pruebas se han hecho el 09/12/2026 en Ubuntu sobre WSL2, con el clúster creado desde `k3d/cluster.yaml` (1 server y 2 agents, K3s v1.35.5) y desplegado con `make cluster secret deploy`.

| Prueba | Resultado |
|---|---|
| 1. Autorreparación | El Deployment crea un Pod nuevo al momento |
| 2. Reparto de carga | 30 peticiones repartidas 10, 10 y 10 entre los 3 Pods |
| 3. Escalado | Envíos pasa de 3 a 5 réplicas y baja a 2 |
| 4. Actualización y vuelta atrás | whoami v1.11.0 a v1.12.0 y vuelta a v1.11.0 sin cortes |
| 5. Caída de un nodo | Caída total de unos 6 minutos porque Traefik estaba en el nodo parado; después todo se recupera solo |
| 6a. Borrar el Pod de PostgreSQL | Los datos se mantienen |
| 6b. make stop y make start | Los datos se mantienen |
| 6c. make destroy y volver a crear | Los datos se pierden |
| 7. Reconstrucción total | 1 minuto y 7 segundos hasta las 3 URLs respondiendo |

## 0. Despliegue y comprobación inicial

Antes de las pruebas se crea el clúster y se despliega cada servicio.

![Clúster creado](img/01-cluster-creado.png)

![Web desplegada](img/02-web-desplegada.png)

![Envíos desplegado](img/03-envios-desplegado.png)

![PostgreSQL desplegado](img/04-postgres-desplegado.png)

![Adminer e Ingress](img/05-adminer-ingress.png)

Las 3 URLs desde el navegador de Windows:

![Web](img/06-navegador-web.png)

![Envíos](img/07-navegador-envios.png)

![Adminer conectado a PostgreSQL por el nombre del Service](img/08-navegador-adminer.png)

`make test` y `make images`:

![make test](img/09-make-test.png)

![make images](img/10-make-images.png)

Pipeline de GitHub Actions en verde, con el despliegue en un clúster k3d limpio:

![Pipeline en verde](img/11-pipeline-verde.png)

## 1. Autorreparación

Se borra uno de los 2 Pods de la web y se comprueba que el Deployment crea otro.

```bash
kubectl -n mini-nortelog get pods -l app=web
kubectl -n mini-nortelog delete pod $(kubectl -n mini-nortelog get pods -l app=web -o name | head -1 | cut -d/ -f2)
kubectl -n mini-nortelog get pods -l app=web
```

![Prueba 1](img/12-prueba1-autorreparacion.png)

Al borrar `web-669c9759c5-tsvm8`, el ReplicaSet del Deployment ve que hay 1 Pod en lugar de los 2 que pide `replicas: 2` y crea `web-669c9759c5-nvm4z` en ese mismo segundo. Nadie tiene que intervenir: Kubernetes compara siempre el estado real con el estado deseado y corrige la diferencia.

## 2. Reparto de carga

Se hacen varias peticiones seguidas a Envíos a través del Ingress y se mira qué Pod contesta cada una.

```bash
for i in $(seq 1 12); do curl -s -H "Host: envios.nortelog.localhost" http://localhost:8080 | grep Hostname; done
for i in $(seq 1 30); do curl -s -H "Host: envios.nortelog.localhost" http://localhost:8080 | grep Hostname; done | sort | uniq -c
```

![Prueba 2](img/13-prueba2-reparto.png)

Las peticiones van pasando por los 3 Pods y, de 30 peticiones, cada Pod atiende exactamente 10. Traefik conoce los Pods del Service `envios` y reparte por turnos (round robin) entre los que están listos.

## 3. Escalado

```bash
kubectl -n mini-nortelog scale deployment envios --replicas=5
kubectl -n mini-nortelog rollout status deployment envios
kubectl -n mini-nortelog get pods -l app=envios -o wide
kubectl -n mini-nortelog scale deployment envios --replicas=2
sleep 5
kubectl -n mini-nortelog get pods -l app=envios -o wide
```

![Prueba 3](img/14-prueba3-escalado.png)

Al subir a 5 réplicas aparecen 2 Pods nuevos (3 segundos de edad) repartidos entre agent-0 y agent-1. Al bajar a 2, Kubernetes elimina 3 Pods y deja 2. El Service empieza o deja de mandar tráfico a cada Pod sin tocar nada más. Después de la prueba se vuelve a 3 réplicas con `make deploy`, que aplica lo que hay en Git.

## 4. Actualización y vuelta atrás

```bash
kubectl -n mini-nortelog set image deployment/envios whoami=traefik/whoami:v1.12.0
kubectl -n mini-nortelog rollout status deployment envios
kubectl -n mini-nortelog get deploy envios -o wide
kubectl -n mini-nortelog rollout history deployment envios
kubectl -n mini-nortelog rollout undo deployment envios
kubectl -n mini-nortelog rollout status deployment envios
kubectl -n mini-nortelog get deploy envios -o wide
```

![Prueba 4](img/15-prueba4-actualizacion.png)

El cambio de imagen crea la revisión 2. Con la estrategia RollingUpdate, Kubernetes crea un Pod nuevo, espera a que pase la readinessProbe y solo entonces quita uno viejo, así que el servicio no se corta. `rollout undo` vuelve a la revisión anterior (v1.11.0) de la misma forma.

El aviso de `kubectl` indica que el `undo` no actualiza la anotación que usa `kubectl apply`. Por eso, después de la prueba se ejecuta `make deploy` para que el clúster vuelva a coincidir con los manifiestos del repositorio.

## 5. Caída de un nodo

Situación antes de parar el nodo: en agent-1 hay un Pod de la web y uno de Envíos. PostgreSQL y Adminer están en agent-0.

```bash
make deploy
kubectl -n mini-nortelog get pods -o wide
```

![Prueba 5, antes](img/16-prueba5-antes.png)

Se para el agent-1 y cada 10 segundos se prueban los 3 servicios y el estado del nodo:

```bash
k3d node stop k3d-mini-nortelog-agent-1
for i in $(seq 1 42); do echo "$(date +%T) web=$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: web.nortelog.localhost' localhost:8080) envios=$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: envios.nortelog.localhost' localhost:8080) adminer=$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: adminer.nortelog.localhost' localhost:8080) nodo=$(kubectl get node k3d-mini-nortelog-agent-1 --no-headers | awk '{print $2}')"; sleep 10; done
kubectl get nodes
kubectl -n mini-nortelog get pods -o wide
```

![Prueba 5, caída](img/17-prueba5-caida.png)

![Prueba 5, recuperación](img/18-prueba5-recuperacion.png)

```bash
kubectl -n kube-system get pods -o wide | grep -E "NAME|traefik"
```

![Prueba 5, Traefik](img/19-prueba5-traefik.png)

Qué ha pasado:

| Hora | Qué se ve |
|---|---|
| 11:55:07 | Se para agent-1. Los 3 servicios dejan de responder (000) |
| 11:56:06 | Kubernetes marca agent-1 como NotReady, unos 60 segundos después |
| 11:56 a 12:01 | Los 3 servicios siguen sin responder |
| 12:01:18 | Los 3 servicios vuelven a responder con 200 |
| 12:01:38 | Un fallo puntual de la web mientras arranca su Pod nuevo |
| 12:01:50 | Todo responde de forma estable |

- **Qué sigue respondiendo:** nada. Lo esperado era que solo fallara una parte de las peticiones de web y envíos, pero cayó todo, incluido Adminer, que estaba en agent-0. La causa es que el único Pod de **Traefik** (`traefik-9bcdbbd9-xkf4f`) estaba en agent-1. Traefik es la entrada de todas las URLs, así que al caer su nodo no entraba ninguna petición. El Ingress era un punto único de fallo.
- **Qué se recupera solo:** todo. Kubernetes espera 5 minutos (la tolerancia por defecto `node.kubernetes.io/unreachable` de 300 segundos) antes de dar por perdidos los Pods de un nodo que no responde. Pasado ese tiempo crea Pods nuevos en los nodos que quedan: `traefik-9bcdbbd9-zvl84` en agent-0, `envios-...-kpsqc` y `web-...-9bx48`. Los Pods antiguos se quedan en `Terminating` hasta que el nodo vuelve.
- **Cuánto tarda:** unos 6 minutos sin servicio: 1 minuto hasta que el nodo pasa a NotReady más los 5 minutos de tolerancia y lo que tarda en arrancar el Pod nuevo de Traefik.

Después se vuelve a arrancar el nodo:

```bash
k3d node start k3d-mini-nortelog-agent-1
kubectl wait --for=condition=Ready node/k3d-mini-nortelog-agent-1 --timeout=120s
kubectl get nodes
kubectl -n mini-nortelog get pods -o wide
make test
```

![Prueba 5, vuelta del nodo](img/20-prueba5-vuelta-nodo.png)

El nodo vuelve a `Ready` en pocos segundos, los Pods que estaban en `Terminating` se eliminan y las 3 URLs responden. Kubernetes no vuelve a mover los Pods al agent-1: se quedan donde se crearon.

Para evitar esta caída total en un entorno real habría que tener Traefik con 2 o más réplicas en nodos distintos y bajar el tiempo de tolerancia de los Pods.

## 6. Persistencia en tres niveles

Se crea la tabla `envios` con 3 filas:

```bash
kubectl -n mini-nortelog exec -i deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'EOF'
CREATE TABLE envios (id serial PRIMARY KEY, destino text, estado text);
INSERT INTO envios (destino, estado) VALUES ('Bilbao', 'en reparto'), ('Santander', 'entregado'), ('Oviedo', 'en almacén');
SELECT * FROM envios;
EOF
```

![Prueba 6, tabla](img/21-prueba6-tabla.png)

Dónde guarda realmente los datos local-path:

```bash
kubectl get pv -o custom-columns=PV:.metadata.name,RUTA:.spec.local.path,NODO:.spec.nodeAffinity.required.nodeSelectorTerms[0].matchExpressions[0].values[0]
docker exec k3d-mini-nortelog-agent-0 ls /var/lib/rancher/k3s/storage
```

![Prueba 6, ruta](img/22-prueba6-ruta.png)

local-path no usa un disco externo: crea una carpeta en `/var/lib/rancher/k3s/storage` del nodo donde se programó el Pod, y ata el volumen (PV) a ese nodo. En k3d los nodos son contenedores de Docker, así que esa carpeta está **dentro del sistema de ficheros del contenedor** `k3d-mini-nortelog-agent-0`. Los datos viven lo mismo que viva ese contenedor.

### 6a. Borrar el Pod de PostgreSQL

```bash
kubectl -n mini-nortelog get pods -l app=postgres -o wide
kubectl -n mini-nortelog delete pod -l app=postgres
kubectl -n mini-nortelog wait --for=condition=Ready pod -l app=postgres --timeout=120s
kubectl -n mini-nortelog get pods -l app=postgres -o wide
kubectl -n mini-nortelog exec deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT * FROM envios;"'
```

![Prueba 6a](img/23-prueba6a-borrar-pod.png)

**Los datos sobreviven.** El Pod es desechable, pero el PVC `postgres-datos` no se borra. El Pod nuevo (`postgres-5998b8985c-tknzs`) monta el mismo volumen y, como el PV está atado a agent-0, se crea otra vez en agent-0.

### 6b. make stop y make start

```bash
make stop
docker ps -a --filter name=k3d-mini-nortelog --format "{{.Names}}  {{.Status}}"
make start
kubectl -n mini-nortelog wait --for=condition=Ready pod -l app=postgres --timeout=180s
kubectl -n mini-nortelog exec deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT * FROM envios;"'
```

![Prueba 6b](img/24-prueba6b-stop-start.png)

**Los datos sobreviven.** `k3d cluster stop` para los contenedores de los nodos (quedan en `Exited`) pero no los borra. Un contenedor parado conserva su sistema de ficheros, así que la carpeta de local-path sigue en el agent-0 y PostgreSQL la vuelve a encontrar al arrancar.

### 6c. make destroy y volver a crear el clúster

```bash
make destroy
docker ps -a --filter name=k3d-mini-nortelog --format "{{.Names}}  {{.Status}}"
time make cluster secret deploy test
kubectl -n mini-nortelog exec deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT * FROM envios;"'
```

![Prueba 6c, destroy](img/25-prueba6c-destroy.png)

![Prueba 6c y 7, reconstrucción](img/26-prueba7-reconstruccion.png)

**Los datos se pierden** (`relation "envios" does not exist`). `k3d cluster delete` borra los contenedores de los nodos, y con ellos la carpeta `/var/lib/rancher/k3s/storage` donde estaba el volumen. Al crear el clúster de nuevo, el PVC es nuevo, la carpeta está vacía y PostgreSQL inicia una base de datos limpia.

Conclusión: con local-path en k3d, los datos sobreviven a todo menos a borrar el clúster. Para que sobrevivieran habría que montar una carpeta de WSL en los nodos (`volumes` en `k3d/cluster.yaml`), usar un almacenamiento externo al clúster o hacer copias de seguridad con `pg_dump` antes de destruirlo.

## 7. Reconstrucción total

Es la misma ejecución de la prueba 6c: desde el clúster borrado (sin ningún contenedor de `k3d-mini-nortelog`) hasta las 3 URLs funcionando.

```bash
time make cluster secret deploy test
```

Resultado: **1 minuto y 7 segundos** (`real 1m7.063s`), con las 3 URLs devolviendo 200. Las imágenes se descargan de nuevo porque los nodos son contenedores nuevos; con `make cluster images secret deploy test` se cargan desde el Docker local sin depender de Docker Hub.
