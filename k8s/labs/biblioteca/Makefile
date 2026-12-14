ENTORNO ?= desarrollo
NS = $(if $(filter produccion,$(ENTORNO)),biblioteca-prod,biblioteca-dev)

.PHONY: help ver validar deploy test estado borrar todo
.DEFAULT_GOAL := help

help:
	@echo "Uso: make <objetivo> [ENTORNO=desarrollo|produccion]"
	@echo "  help     Muestra esta ayuda"
	@echo "  ver      Muestra el YAML final de la variante"
	@echo "  validar  Comprueba que las dos variantes se generan"
	@echo "  deploy   Aplica la variante y espera a los Deployments"
	@echo "  test     Comprueba web y catalogo desde un Pod temporal"
	@echo "  estado   Muestra Deployments y Services en todos los namespaces"
	@echo "  borrar   Borra la variante indicada"
	@echo "  todo     Ejecuta validar, deploy y test"

ver:
	kubectl kustomize overlays/$(ENTORNO)

validar:
	kubectl kustomize overlays/desarrollo > /dev/null
	kubectl kustomize overlays/produccion > /dev/null
	@echo "Las dos variantes se generan correctamente"

deploy:
	kubectl apply -k overlays/$(ENTORNO)
	kubectl -n $(NS) rollout status deployment/web --timeout=120s
	kubectl -n $(NS) rollout status deployment/catalogo --timeout=120s

test:
	kubectl -n $(NS) run test-$(ENTORNO) --rm -i -q --restart=Never --image=busybox:1.36 -- sh -c 'wget -qO- -T 5 http://web > /dev/null && echo "web OK" && wget -qO- -T 5 http://catalogo'

estado:
	kubectl get deployments,services -A -l part-of=biblioteca

borrar:
	kubectl delete -k overlays/$(ENTORNO) --ignore-not-found

todo: validar deploy test
