# RB-01: despliegue desde cero

| Campo | Valor |
|---|---|
| Objetivo | Tener el entorno mini-nortelog funcionando desde un equipo sin clúster |
| Tiempo estimado | 5 minutos (el despliegue en sí tarda alrededor de 1 minuto) |
| Entorno | Windows con WSL2 y Ubuntu |
| Resultado esperado | Las 3 URLs de NorteLog responden en el puerto 8080 |

## 1. Comprobaciones previas

```bash
docker version --format '{{.Server.Version}}'
k3d version
kubectl version --client
make --version | head -1
free -h
```

- Docker tiene que responder sin `permission denied`. Si falla, añadir el usuario al grupo docker con `sudo usermod -aG docker $USER`, salir de WSL con `exit` y volver a entrar.
- Hace falta tener al menos 4 GB de memoria libre en WSL.
- El puerto 8080 tiene que estar libre:

```bash
sudo ss -ltnp | grep 8080
```

Si sale algo, ver el apartado de problemas habituales.

## 2. Obtener el código y las credenciales

```bash
git clone https://github.com/2alberto2006-jpg/mini-nortelog-k8s.git
cd mini-nortelog-k8s
cp .env.example .env
```

Cambiar la contraseña de `POSTGRES_PASSWORD` en el `.env` si el entorno no es de pruebas. El `.env` está en el `.gitignore` y nunca se sube.

## 3. Crear el clúster y desplegar

```bash
make cluster secret deploy test
```

Si Docker Hub no está disponible o limita las descargas:

```bash
make cluster images secret deploy test
```

## 4. Verificación

```bash
kubectl get nodes
kubectl -n mini-nortelog get pods -o wide
kubectl -n mini-nortelog get ingress
```

- Los 3 nodos en `Ready`.
- Todos los Pods en `Running`: 2 de web, 3 de envíos, 1 de PostgreSQL y 1 de Adminer.
- `make test` muestra 200 en las 3 URLs.

Desde el navegador de Windows:

- http://web.nortelog.localhost:8080
- http://envios.nortelog.localhost:8080
- http://adminer.nortelog.localhost:8080

## 5. Parar, arrancar y borrar

| Acción | Comando | Datos de PostgreSQL |
|---|---|---|
| Liberar memoria sin perder nada | `make stop` | Se conservan |
| Volver a usarlo | `make start` | Se conservan |
| Borrar el entorno | `make destroy` | Se pierden |

## Problemas habituales

| Síntoma | Causa | Solución |
|---|---|---|
| `permission denied ... docker.sock` | El usuario no está en el grupo docker | `sudo usermod -aG docker $USER`, `exit` y volver a entrar en WSL |
| `make cluster` falla con `failed to bind host port 0.0.0.0:8080: address already in use` | Otro programa o contenedor usa el 8080, por ejemplo uno de Docker Desktop | En PowerShell, `netstat -ano \| findstr :8080` y `docker ps` para encontrarlo, y pararlo con `docker stop <nombre>` |
| `make images` da `content digest ... not found` | Con Docker 29, `docker save` incluye arquitecturas que no están descargadas | El Makefile ya exporta solo `linux/amd64`; usar `make images` del repositorio |
| `make test` falla justo después de crear el clúster | Traefik aún está arrancando | `make test` reintenta 15 veces; si sigue fallando, `kubectl -n kube-system get pods` y esperar a que Traefik esté `Running` |
| Un Pod de PostgreSQL en `CreateContainerConfigError` | Falta el Secret | Ejecutar `make secret` y después `make deploy` |
