# =============================================================================
# Saleor Test Environment — Makefile
# =============================================================================
# Comandos disponíveis: make help
# =============================================================================

.PHONY: help up down restart logs status setup seed \
        test-k6 test-jmeter test-gatling test-locust test-artillery test-pytest \
        test-all report clean-reports \
        db-shell redis-shell api-shell \
        grafana prometheus jaeger mailhog locust

COMPOSE        = docker compose
COMPOSE_TEST   = docker compose --profile testing
PROJECT        = saleor-test

# =============================================================================
# Cores para output
# =============================================================================
CYAN   = \033[0;36m
GREEN  = \033[0;32m
YELLOW = \033[0;33m
RED    = \033[0;31m
RESET  = \033[0m
BOLD   = \033[1m

# =============================================================================
# Ajuda
# =============================================================================
help: ## Mostra esta mensagem de ajuda
	@echo ""
	@echo "$(BOLD)$(CYAN)╔══════════════════════════════════════════════════════╗$(RESET)"
	@echo "$(BOLD)$(CYAN)║      Saleor Test Environment — Comandos Make         ║$(RESET)"
	@echo "$(BOLD)$(CYAN)╚══════════════════════════════════════════════════════╝$(RESET)"
	@echo ""
	@echo "$(BOLD)$(GREEN)▸ INFRAESTRUTURA$(RESET)"
	@grep -E '^(up|down|restart|logs|status|setup|seed):.*##' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(BOLD)$(GREEN)▸ TESTES DE CARGA$(RESET)"
	@grep -E '^test-[^:]+:.*##' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(BOLD)$(GREEN)▸ MONITORAMENTO$(RESET)"
	@grep -E '^(grafana|prometheus|jaeger|mailhog|locust):.*##' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(BOLD)$(GREEN)▸ BANCO / DEBUG$(RESET)"
	@grep -E '^(db-shell|redis-shell|api-shell|clean):.*##' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, $$2}'
	@echo ""
	@echo "$(BOLD)Acesso rápido:$(RESET)"
	@echo "  API GraphQL  → http://localhost:8000/graphql/"
	@echo "  Dashboard    → http://localhost:9000"
	@echo "  Storefront   → http://localhost:3000"
	@echo "  Grafana      → http://localhost:3001  (admin/admin)"
	@echo "  Prometheus   → http://localhost:9090"
	@echo "  Jaeger       → http://localhost:16686"
	@echo "  Mailhog      → http://localhost:8025"
	@echo "  Locust       → http://localhost:8089"
	@echo ""

# =============================================================================
# INFRAESTRUTURA
# =============================================================================
up: ## Sobe todos os serviços principais
	@echo "$(CYAN)▸ Iniciando ambiente Saleor...$(RESET)"
	$(COMPOSE) up -d
	@echo "$(GREEN)✓ Serviços iniciados!$(RESET)"
	@make status

down: ## Para e remove todos os containers
	@echo "$(YELLOW)▸ Parando serviços...$(RESET)"
	$(COMPOSE) --profile testing down
	@echo "$(GREEN)✓ Serviços parados.$(RESET)"

down-v: ## Para e remove containers + volumes (dados apagados!)
	@echo "$(RED)▸ Removendo containers e volumes...$(RESET)"
	$(COMPOSE) --profile testing down -v
	@echo "$(GREEN)✓ Limpeza completa.$(RESET)"

restart: ## Reinicia todos os serviços
	@make down && make up

logs: ## Mostra logs de todos os serviços
	$(COMPOSE) logs -f

logs-%: ## Mostra logs de um serviço específico (ex: make logs-saleor-api)
	$(COMPOSE) logs -f $*

status: ## Mostra status de todos os containers
	@echo ""
	@echo "$(BOLD)$(CYAN)Status dos serviços:$(RESET)"
	$(COMPOSE) ps
	@echo ""

setup: ## Configuração inicial completa (primeiro uso)
	@echo "$(CYAN)▸ Executando setup inicial...$(RESET)"
	@mkdir -p reports/{k6,gatling,artillery,pytest,jmeter}
	@chmod +x scripts/*.sh 2>/dev/null || true
	$(COMPOSE) up -d postgres redis
	@echo "$(YELLOW)  Aguardando banco de dados...$(RESET)"
	@sleep 10
	$(COMPOSE) up -d saleor-api
	@echo "$(YELLOW)  Aguardando API inicializar...$(RESET)"
	@sleep 30
	$(COMPOSE) exec saleor-api python manage.py migrate
	$(COMPOSE) exec saleor-api python manage.py collectstatic --no-input
	$(COMPOSE) exec saleor-api python manage.py createsuperuser \
		--email admin@example.com --no-input || true
	$(COMPOSE) up -d
	@echo "$(GREEN)✓ Setup completo!$(RESET)"
	@echo "  Acesse o dashboard: http://localhost:9000"
	@echo "  Email: admin@example.com | Senha: admin"

seed: ## Popula o banco com dados de exemplo para testes
	@echo "$(CYAN)▸ Inserindo dados de teste...$(RESET)"
	$(COMPOSE) exec saleor-api python manage.py populatedb --createsuperuser
	@echo "$(GREEN)✓ Dados inseridos!$(RESET)"

migrate: ## Executa as migrations do Django
	$(COMPOSE) exec saleor-api python manage.py migrate

# =============================================================================
# TESTES
# =============================================================================

# k6 — Teste de carga
test-k6: ## Executa teste de carga com k6
	@echo "$(CYAN)▸ Iniciando teste k6...$(RESET)"
	@mkdir -p reports/k6
	$(COMPOSE) run --rm \
		-e K6_INFLUXDB_ADDR=http://influxdb:8086 \
		-e K6_INFLUXDB_TOKEN=saleor-test-token-12345 \
		-e K6_INFLUXDB_ORGANIZATION=saleor-tests \
		-e K6_INFLUXDB_BUCKET=k6-metrics \
		k6 run \
		--out json=/results/result.json \
		--summary-export=/results/summary.json \
		/scripts/saleor-load-test.js
	@echo "$(GREEN)✓ Teste k6 finalizado! Relatório: reports/k6/$(RESET)"

test-k6-smoke: ## Executa smoke test com k6 (1 usuário, 1 minuto)
	$(COMPOSE) run --rm k6 run \
		-e SCENARIO=smoke \
		/scripts/saleor-load-test.js

test-k6-stress: ## Executa stress test com k6 (pico de carga)
	$(COMPOSE) run --rm k6 run \
		-e SCENARIO=stress \
		/scripts/saleor-load-test.js

# JMeter — Teste de carga
test-jmeter: ## Executa plano de teste JMeter
	@echo "$(CYAN)▸ Iniciando teste JMeter...$(RESET)"
	@mkdir -p reports/jmeter
	$(COMPOSE) run --rm jmeter \
		jmeter -n \
		-t /jmeter/tests/saleor-test-plan.jmx \
		-l /jmeter/results/results.jtl \
		-e -o /jmeter/results/report \
		-Jbase_url=saleor-api \
		-Jbase_port=8000
	@cp -r tests/jmeter/results/report reports/jmeter/ 2>/dev/null || true
	@echo "$(GREEN)✓ Teste JMeter finalizado!$(RESET)"

# Gatling — Teste de desempenho
test-gatling: ## Executa simulação Gatling
	@echo "$(CYAN)▸ Iniciando simulação Gatling...$(RESET)"
	@mkdir -p reports/gatling
	$(COMPOSE) run --rm gatling
	@echo "$(GREEN)✓ Simulação Gatling finalizada! Relatório: reports/gatling/$(RESET)"

# Locust — Teste de carga em Python
locust: ## Inicia UI do Locust no navegador
	@echo "$(CYAN)▸ Iniciando Locust Web UI...$(RESET)"
	$(COMPOSE) --profile testing up -d locust
	@echo "$(GREEN)✓ Locust disponível em http://localhost:8089$(RESET)"

test-locust: ## Executa teste Locust headless (sem UI)
	@echo "$(CYAN)▸ Executando teste Locust headless...$(RESET)"
	@mkdir -p reports/locust
	$(COMPOSE) run --rm locust \
		-f /mnt/locust/locustfile.py \
		--host=http://saleor-api:8000 \
		--headless \
		--users 50 \
		--spawn-rate 5 \
		--run-time 2m \
		--html=/mnt/locust/report.html \
		--csv=/mnt/locust/report
	@cp tests/locust/report.html reports/locust/ 2>/dev/null || true
	@echo "$(GREEN)✓ Teste Locust finalizado!$(RESET)"

# Artillery — Teste de carga YAML-driven
test-artillery: ## Executa cenário Artillery
	@echo "$(CYAN)▸ Iniciando teste Artillery...$(RESET)"
	@mkdir -p reports/artillery
	$(COMPOSE) run --rm artillery run \
		--output /reports/report.json \
		/scripts/saleor-test.yml
	$(COMPOSE) run --rm artillery report \
		--output /reports/report.html \
		/reports/report.json
	@echo "$(GREEN)✓ Teste Artillery finalizado!$(RESET)"

# Pytest — Testes funcionais
test-pytest: ## Executa testes funcionais com Pytest
	@echo "$(CYAN)▸ Executando testes funcionais...$(RESET)"
	@mkdir -p reports/pytest
	$(COMPOSE) run --rm pytest
	@echo "$(GREEN)✓ Testes funcionais finalizados! Relatório: reports/pytest/$(RESET)"

# Todos os testes
test-all: ## Executa todos os testes sequencialmente
	@echo "$(BOLD)$(CYAN)▸ Executando suíte completa de testes...$(RESET)"
	@make test-pytest
	@make test-k6
	@make test-locust
	@make test-artillery
	@make test-gatling
	@echo ""
	@echo "$(BOLD)$(GREEN)✓ Suíte completa finalizada!$(RESET)"
	@make report

# =============================================================================
# MONITORAMENTO
# =============================================================================
grafana: ## Abre Grafana no navegador
	@echo "$(CYAN)Grafana → http://localhost:3001 (admin/admin)$(RESET)"

prometheus: ## Abre Prometheus no navegador
	@echo "$(CYAN)Prometheus → http://localhost:9090$(RESET)"

jaeger: ## Abre Jaeger Tracing UI
	@echo "$(CYAN)Jaeger → http://localhost:16686$(RESET)"

mailhog: ## Abre Mailhog (captura de e-mails)
	@echo "$(CYAN)Mailhog → http://localhost:8025$(RESET)"

# =============================================================================
# RELATÓRIOS
# =============================================================================
report: ## Gera relatório consolidado HTML de todos os testes
	@echo "$(CYAN)▸ Gerando relatório consolidado...$(RESET)"
	@bash scripts/generate-report.sh
	@echo "$(GREEN)✓ Relatório gerado: reports/index.html$(RESET)"

clean-reports: ## Remove todos os relatórios anteriores
	@echo "$(YELLOW)▸ Limpando relatórios...$(RESET)"
	@rm -rf reports/{k6,gatling,artillery,pytest,jmeter}/*
	@echo "$(GREEN)✓ Relatórios limpos.$(RESET)"

# =============================================================================
# DEBUG / BANCO
# =============================================================================
db-shell: ## Abre shell do PostgreSQL
	$(COMPOSE) exec postgres psql -U saleor -d saleor

redis-shell: ## Abre shell do Redis
	$(COMPOSE) exec redis redis-cli

api-shell: ## Abre Django shell
	$(COMPOSE) exec saleor-api python manage.py shell

api-bash: ## Abre bash no container da API
	$(COMPOSE) exec saleor-api bash

clean: ## Remove containers, volumes e imagens locais
	@echo "$(RED)▸ Limpeza completa...$(RESET)"
	$(COMPOSE) --profile testing down -v --rmi local
	@echo "$(GREEN)✓ Limpeza concluída.$(RESET)"
