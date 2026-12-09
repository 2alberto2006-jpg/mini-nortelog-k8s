CLUSTER := mini-nortelog
NS := mini-nortelog
IMAGES := nginx:1.30.8-alpine traefik/whoami:v1.11.0 postgres:18.7-alpine adminer:5.5.1

.PHONY: cluster secret deploy test images stop start destroy

cluster:
	k3d cluster create --config k3d/cluster.yaml

secret:
	kubectl create namespace $(NS) --dry-run=client -o yaml | kubectl apply -f -
	kubectl -n $(NS) create secret generic postgres-credenciales --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -

deploy:
	kubectl apply -k k8s
	kubectl -n $(NS) wait --for=condition=Available deployment --all --timeout=180s

stop:
	k3d cluster stop $(CLUSTER)

start:
	k3d cluster start $(CLUSTER)

destroy:
	k3d cluster delete $(CLUSTER)

test:
	for h in web envios adminer; do curl -fsS --retry 15 --retry-all-errors --retry-delay 2 -o /dev/null -w "$$h.nortelog.localhost %{http_code}\n" -H "Host: $$h.nortelog.localhost" http://localhost:8080 || exit 1; done

images:
	for i in $(IMAGES); do docker pull --platform linux/amd64 $$i; done
	docker save --platform linux/amd64 -o imagenes.tar $(IMAGES)
	k3d image import -c $(CLUSTER) imagenes.tar
	rm -f imagenes.tar
