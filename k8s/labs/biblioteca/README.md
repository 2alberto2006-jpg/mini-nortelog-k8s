# Biblioteca municipal de Villanorte en Kubernetes

Despliegue de la web y del catálogo de la biblioteca con Kustomize (una base y dos variantes) y gestionado con un Makefile.

## Estructura

```
biblioteca/
├── Makefile
├── README.md
├── base/
│   ├── kustomization.yaml
│   ├── web-deployment.yaml
│   ├── web-service.yaml
│   ├── catalogo-deployment.yaml
│   └── catalogo-service.yaml
└── overlays/
    ├── desarrollo/
    │   ├── kustomization.yaml
    │   ├── namespace.yaml
    │   └── patch-catalogo.yaml
    └── produccion/
        ├── kustomization.yaml
        ├── namespace.yaml
        ├── patch-catalogo.yaml
        └── patch-web.yaml
```

## Diagrama

```mermaid
flowchart LR
    P[Pod temporal de make test] --> SW
    P --> SC
    subgraph NS[Namespace biblioteca-dev o biblioteca-prod]
        SW[Service web<br>ClusterIP 80] -->|targetPort http| DW[Deployment web<br>nginx:1.27.4-alpine<br>puerto 80]
        SC[Service catalogo<br>ClusterIP 80] -->|targetPort 5678| DC[Deployment catalogo<br>hashicorp/http-echo:1.0.0<br>puerto 5678]
    end
```

| | Desarrollo | Producción |
|---|---|---|
| Namespace | biblioteca-dev | biblioteca-prod |
| Etiqueta | entorno: desarrollo | entorno: produccion |
| Réplicas web / catalogo | 1 / 1 | 3 / 2 |
| Texto del catálogo | ... [DESARROLLO] | ... [PRODUCCION] |
| Límite de memoria de web | 128Mi (base) | 256Mi |

## Uso del Makefile

Por defecto se trabaja con desarrollo. Para producción se añade `ENTORNO=produccion`.

| Comando | Qué hace |
|---|---|
| `make` o `make help` | Muestra la ayuda |
| `make ver` | Muestra el YAML final de la variante sin aplicarlo |
| `make validar` | Comprueba que las dos variantes se generan sin errores |
| `make deploy` | Aplica la variante y espera a que web y catalogo estén listos |
| `make test` | Lanza un Pod temporal con busybox que llama a `http://web` y `http://catalogo` y muestra el texto del catálogo. Si alguno no responde, falla |
| `make estado` | Muestra los Deployments y Services con la etiqueta `part-of=biblioteca` en todos los namespaces |
| `make borrar` | Borra la variante, incluido su namespace |
| `make todo` | Ejecuta validar, deploy y test |

Ejemplos:

```
make todo
make todo ENTORNO=produccion
make borrar ENTORNO=produccion
```

## Salida de make estado (los dos entornos a la vez)

```
kubectl get deployments,services -A -l part-of=biblioteca
NAMESPACE         NAME                       READY   UP-TO-DATE   AVAILABLE   AGE
biblioteca-dev    deployment.apps/catalogo   1/1     1            1           13s
biblioteca-dev    deployment.apps/web        1/1     1            1           13s
biblioteca-prod   deployment.apps/catalogo   2/2     2            2           9s
biblioteca-prod   deployment.apps/web        3/3     3            3           9s

NAMESPACE         NAME               TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)   AGE
biblioteca-dev    service/catalogo   ClusterIP   10.43.88.224    <none>        80/TCP    13s
biblioteca-dev    service/web        ClusterIP   10.43.31.57     <none>        80/TCP    13s
biblioteca-prod   service/catalogo   ClusterIP   10.43.159.144   <none>        80/TCP    9s
biblioteca-prod   service/web        ClusterIP   10.43.42.46     <none>        80/TCP    9s
```

## Salida de make test en los dos entornos

```
$ make test
kubectl -n biblioteca-dev run test-desarrollo --rm -i -q --restart=Never --image=busybox:1.36 -- sh -c 'wget -qO- -T 5 http://web > /dev/null && echo "web OK" && wget -qO- -T 5 http://catalogo'
web OK
Catálogo de la Biblioteca de Villanorte [DESARROLLO]
$ make test ENTORNO=produccion
kubectl -n biblioteca-prod run test-produccion --rm -i -q --restart=Never --image=busybox:1.36 -- sh -c 'wget -qO- -T 5 http://web > /dev/null && echo "web OK" && wget -qO- -T 5 http://catalogo'
web OK
Catálogo de la Biblioteca de Villanorte [PRODUCCION]
```

## Comprobaciones

| N.º | Comprobación | Resultado |
|---|---|---|
| 1 | `make todo` y `make todo ENTORNO=produccion` dejan las dos variantes funcionando a la vez | Correcto: `make estado` muestra biblioteca-dev y biblioteca-prod a la vez |
| 2 | `make test` muestra el texto correcto en cada entorno | Correcto: [DESARROLLO] y [PRODUCCION] |
| 3 | `make estado` muestra las réplicas correctas | Correcto: dev 1/1 y 1/1, prod 3/3 (web) y 2/2 (catalogo) |
| 4 | `make ver ENTORNO=produccion` muestra el límite de memoria de web duplicado | Correcto: 128Mi en la base y 256Mi en producción |
| 5 | Cambiar la versión de nginx en un único fichero llega a los dos entornos | Correcto: cambiada en `base/web-deployment.yaml` de 1.27.3 a 1.27.4 y los dos entornos usan `nginx:1.27.4-alpine` |
| 6 | Un fichero mal escrito en resources hace fallar `make validar` antes de desplegar | Correcto: con `web-servce.yaml` en la base, `make todo` se para en validar con error y no aplica nada |
| 7 | `make borrar` en los dos entornos no deja rastro | Correcto: `make estado` devuelve `No resources found` y ya no existen los namespaces |

Salida de la comprobación 4:

```
$ grep -A3 limits base/web-deployment.yaml
            limits:
              cpu: 200m
              memory: 128Mi
$ make ver ENTORNO=produccion | tail -30
kind: Deployment
metadata:
  labels:
    entorno: produccion
    part-of: biblioteca
  name: web
  namespace: biblioteca-prod
spec:
  replicas: 3
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - image: nginx:1.27.3-alpine
        name: web
        ports:
        - containerPort: 80
          name: http
        resources:
          limits:
            cpu: 200m
            memory: 256Mi
          requests:
            cpu: 50m
            memory: 64Mi
```

Salida de la comprobación 5:

```
$ sed -i 's/nginx:1.27.3-alpine/nginx:1.27.4-alpine/' base/web-deployment.yaml
$ grep -rn 'nginx:' base overlays
base/web-deployment.yaml:17:          image: nginx:1.27.4-alpine
$ make ver | grep nginx
      - image: nginx:1.27.4-alpine
$ make ver ENTORNO=produccion | grep nginx
      - image: nginx:1.27.4-alpine
$ kubectl get deployments -A -l part-of=biblioteca -o custom-columns=NAMESPACE:.metadata.namespace,NOMBRE:.metadata.name,IMAGEN:.spec.template.spec.containers[0].image
NAMESPACE         NOMBRE     IMAGEN
biblioteca-dev    catalogo   hashicorp/http-echo:1.0.0
biblioteca-dev    web        nginx:1.27.4-alpine
biblioteca-prod   catalogo   hashicorp/http-echo:1.0.0
biblioteca-prod   web        nginx:1.27.4-alpine
```

Salida de la comprobación 6:

```
$ sed -i 's/- web-service.yaml/- web-servce.yaml/' base/kustomization.yaml
$ make todo
kubectl kustomize overlays/desarrollo > /dev/null
error: accumulating resources: accumulation err='accumulating resources from '../../base': '/home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base' must resolve to a file': recursed accumulation of path '/home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base': accumulating resources: accumulation err='accumulating resources from 'web-servce.yaml': evalsymlink failure on '/home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base/web-servce.yaml' : lstat /home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base/web-servce.yaml: no such file or directory': must build at directory: not a valid directory: evalsymlink failure on '/home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base/web-servce.yaml' : lstat /home/amest/mini-nortelog-k8s/k8s/labs/biblioteca/base/web-servce.yaml: no such file or directory
make: *** [Makefile:22: validar] Error 1
```

Salida de la comprobación 7:

```
$ make estado
kubectl get deployments,services -A -l part-of=biblioteca
No resources found
$ kubectl get namespaces
NAME              STATUS   AGE
default           Active   4m46s
kube-node-lease   Active   4m46s
kube-public       Active   4m46s
kube-system       Active   4m47s
```

## Preguntas

**1. ¿Por qué el namespace se crea en cada variante y no en la base?**

Porque la base es la parte común y no sabe en qué entorno se va a desplegar. En mi código cada variante tiene su `namespace.yaml` y la línea `namespace:` de su `kustomization.yaml` (biblioteca-dev y biblioteca-prod). Así los dos entornos pueden estar a la vez en el clúster aunque los objetos se llamen igual (web y catalogo). Si el namespace estuviera en la base, las dos variantes irían al mismo sitio y una pisaría a la otra. Además, como el namespace es de la variante, `make borrar` lo elimina junto con todo lo que tiene dentro sin tocar el otro entorno.

**2. ¿Qué diferencia hay entre cambiar las réplicas con replicas y hacerlo con un parche?**

Con `replicas:` en el `kustomization.yaml` solo pongo el nombre del Deployment y el número (web 3 y catalogo 2 en producción), sin crear ningún fichero, pero solo sirve para el número de réplicas. Un parche es un trozo de YAML que se mezcla con el Deployment de la base y puede cambiar cualquier campo. Por eso el texto del catálogo y el límite de memoria de web los cambio con parches (`patch-catalogo.yaml` y `patch-web.yaml`). Las réplicas también se podrían cambiar con un parche, pero sería un fichero más para algo que `replicas:` hace en dos líneas.

**3. Si mañana hubiera un entorno de pruebas, ¿qué ficheros crearías y cuáles no tocarías?**

Crearía la carpeta `overlays/pruebas/` con su `kustomization.yaml` (namespace biblioteca-pruebas, etiqueta `entorno: pruebas` y sus réplicas), su `namespace.yaml` y su `patch-catalogo.yaml` con el texto [PRUEBAS], y un `patch-web.yaml` solo si necesita otra memoria. No tocaría nada de `base/` ni de `overlays/desarrollo/` y `overlays/produccion/`. En el Makefile solo cambiaría la línea de `NS` para que sepa el namespace de pruebas y añadiría la nueva variante a `validar`.
