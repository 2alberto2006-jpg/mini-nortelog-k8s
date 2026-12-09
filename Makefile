CLUSTER := mini-nortelog
NS := mini-nortelog

.PHONY: cluster secret deploy stop start destroy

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
