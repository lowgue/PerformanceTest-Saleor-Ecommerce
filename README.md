# ⚡ Saleor Test Environment

Ambiente completo de testes para o **Saleor** (plataforma de e-commerce GraphQL) rodando em Docker, com múltiplas ferramentas de teste de carga, testes funcionais e monitoramento integrado.

---

## 📁 Estrutura do projeto

```
saleor-test-env/
├── docker-compose.yml          # Orquestração principal
├── Makefile                    # Comandos simplificados
├── .env.example                # Variáveis de ambiente
│
├── backend/                    # Configurações do backend Saleor
│   ├── custom-settings.py      # Settings customizados Django
│   └── init-db.sql             # Inicialização do banco
│
├── frontend/                   # Frontend da loja
│   └── storefront/             # Código Next.js (auto-clonado)
│
├── tests/
│   ├── k6/                     # Scripts k6 (JavaScript)
│   │   └── saleor-load-test.js
│   ├── jmeter/                 # Planos JMeter (XML + Dockerfile)
│   │   ├── Dockerfile
│   │   └── saleor-test-plan.jmx
│   ├── gatling/                # Simulações Gatling (Scala)
│   │   ├── Dockerfile
│   │   └── src/test/scala/SaleorSimulation.scala
│   ├── locust/                 # Scripts Locust (Python)
│   │   └── locustfile.py
│   ├── artillery/              # Configurações Artillery (YAML)
│   │   └── saleor-test.yml
│   └── pytest/                 # Testes funcionais (Python)
│       ├── Dockerfile
│       └── test_saleor_api.py
│
├── monitoring/
│   ├── prometheus/
│   │   ├── prometheus.yml      # Configuração de scraping
│   │   └── alerts.yml          # Regras de alertas
│   └── grafana/
│       ├── dashboards/         # JSONs de dashboards
│       └── provisioning/       # Auto-provisionamento
│
├── nginx/
│   └── nginx.conf              # Proxy reverso
│
├── scripts/
│   └── generate-report.sh      # Gerador de relatório consolidado
│
└── reports/                    # Relatórios gerados (git-ignored)
    ├── k6/
    ├── jmeter/
    ├── gatling/
    ├── locust/
    ├── artillery/
    ├── pytest/
    └── index.html              # Relatório consolidado
```

---

## 🚀 Início rápido

### Pré-requisitos

- Docker Engine 24+
- Docker Compose v2
- Make
- 8GB de RAM recomendado

### 1. Clone e configure

```bash
git clone <seu-repo> saleor-test-env
cd saleor-test-env
cp .env.example .env
```

### 2. Setup inicial (primeira vez)

```bash
make setup
```

Isso vai:
- Subir PostgreSQL e Redis
- Aguardar o banco ficar pronto
- Executar as migrations do Django
- Criar o superusuário admin
- Subir todos os serviços

### 3. Popular com dados de exemplo

```bash
make seed
```

### 4. Verificar status

```bash
make status
```

---

## 🌐 Serviços e portas

| Serviço | URL | Credenciais |
|---|---|---|
| **API GraphQL** | http://localhost:8000/graphql/ | — |
| **Storefront** | http://localhost:3000 | — |
| **Dashboard Admin** | http://localhost:9000 | admin@example.com / admin |
| **Nginx (proxy)** | http://localhost:80 | — |
| **Grafana** | http://localhost:3001 | admin / admin |
| **Prometheus** | http://localhost:9090 | — |
| **Jaeger Tracing** | http://localhost:16686 | — |
| **Mailhog** | http://localhost:8025 | — |
| **Locust UI** | http://localhost:8089 | — |
| **InfluxDB** | http://localhost:8086 | admin / adminpassword |
| **PostgreSQL** | localhost:5432 | saleor / saleor_pass |
| **Redis** | localhost:6379 | — |

---

## 🧪 Ferramentas de teste

### k6 — Testes de carga modernos

```bash
# Smoke test (1 usuário, 1 minuto)
make test-k6-smoke

# Load test padrão (rampa de usuários)
make test-k6

# Stress test (pico de carga)
make test-k6-stress
```

Métricas exportadas automaticamente para o InfluxDB e visualizadas no Grafana.

**Cenários disponíveis** via variável `SCENARIO`:
- `smoke` — verifica se a API responde
- `load` — carga normal com rampa
- `stress` — além da capacidade nominal
- `spike` — pico repentino de usuários
- `soak` — carga sustentada longa (30 min)

---

### JMeter — Testes com GUI

```bash
make test-jmeter
```

O plano de testes (`tests/jmeter/saleor-test-plan.jmx`) cobre:
- Listagem de produtos
- Detalhe de produto
- Autenticação
- Checkout

Relatório HTML gerado em `reports/jmeter/report/index.html`.

---

### Gatling — Simulações Scala

```bash
make test-gatling
```

A simulação (`SaleorSimulation.scala`) inclui:
- Navegação anônima (50 usuários simultâneos)
- Usuários autenticados (10 usuários)
- Health checks contínuos

Relatórios HTML avançados em `reports/gatling/`.

**Assertions configuradas:**
- P95 de resposta < 2000ms
- Taxa de sucesso > 95%
- Taxa de falha < 5%

---

### Locust — Load test em Python

```bash
# Inicia a interface web
make locust
# Acesse: http://localhost:8089

# Executa headless (sem UI)
make test-locust
```

**Usuários simulados:**
- `AnonymousShopperUser` (60%) — navegação de loja
- `AuthenticatedShopperUser` (30%) — compras com login
- `HealthCheckUser` (10%) — monitoramento contínuo

---

### Artillery — Testes via YAML

```bash
make test-artillery
```

Configuração em `tests/artillery/saleor-test.yml`:
- Fases: warm-up → carga normal → pico → ramp down
- 3 cenários com pesos diferentes
- Assertions automáticas de P95 e taxa de erro

---

### Pytest — Testes funcionais

```bash
make test-pytest
```

**Suítes de teste:**

| Classe | O que testa |
|---|---|
| `TestHealth` | Saúde da API, endpoint GraphQL |
| `TestProducts` | Listagem, filtros, detalhes de produtos |
| `TestCategories` | Estrutura de categorias, slugs únicos |
| `TestAuthentication` | Login, JWT, proteção de rotas |
| `TestCheckout` | Criação e manipulação de checkout |
| `TestChannels` | Canal padrão ativo e configurado |

Relatório HTML em `reports/pytest/report.html`.

---

### Todos os testes em sequência

```bash
make test-all
```

Executa: pytest → k6 → locust → artillery → gatling

---

## 📊 Monitoramento

### Grafana

Acesse http://localhost:3001 (admin/admin)

Dashboards pré-configurados:
- **k6 Load Testing Results** — métricas de VUs, RPS, latência
- **Saleor API** — requisições, erros, tempo de resposta

### Prometheus

Coleta métricas dos serviços a cada 15s. Acesse http://localhost:9090.

Alertas configurados:
- `APIHighResponseTime` — P95 > 2s por 2 minutos
- `APIHighErrorRate` — Erros 5xx > 5%
- `PostgresDown` — Banco inacessível
- `RedisDown` — Cache inacessível

### Jaeger

Rastreamento distribuído das requisições. Acesse http://localhost:16686.

---

## 📋 Relatório consolidado

```bash
make report
```

Gera `reports/index.html` com links para todos os relatórios individuais e lista de serviços disponíveis.

---

## 🛠️ Comandos úteis

```bash
# Infraestrutura
make up           # Sobe todos os serviços
make down         # Para os serviços
make restart      # Reinicia tudo
make logs         # Logs de todos os serviços
make logs-saleor-api  # Logs de um serviço específico

# Debug
make db-shell     # Shell do PostgreSQL
make redis-shell  # Shell do Redis
make api-shell    # Django shell
make api-bash     # Bash no container da API

# Banco de dados
make migrate      # Executa migrations
make seed         # Popula com dados de exemplo

# Limpeza
make clean-reports  # Remove relatórios anteriores
make down-v         # Remove containers e volumes (ATENÇÃO: apaga dados!)
make clean          # Limpeza completa

# Ajuda
make help         # Lista todos os comandos
```

---

## ⚙️ Variáveis de ambiente

Copie `.env.example` para `.env` e ajuste conforme necessário:

```bash
# API
SECRET_KEY=sua-chave-secreta-aqui
DEBUG=True
ALLOWED_HOSTS=localhost,127.0.0.1

# Banco
POSTGRES_DB=saleor
POSTGRES_USER=saleor
POSTGRES_PASSWORD=saleor_pass

# Admin
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=admin

# InfluxDB (métricas k6)
INFLUXDB_TOKEN=saleor-test-token-12345
```

---

## 🔧 Customização

### Adicionar nova query de teste ao k6

Edite `tests/k6/saleor-load-test.js` e adicione no objeto `QUERIES`:

```javascript
const QUERIES = {
  // ...
  minhaQuery: `
    query { ... }
  `,
};
```

### Ajustar carga do Locust

No `tests/locust/locustfile.py`, mude os pesos dos usuários:

```python
class AnonymousShopperUser(HttpUser):
    weight = 70  # aumenta para 70%

class AuthenticatedShopperUser(HttpUser):
    weight = 20  # reduz para 20%
```

### Adicionar novo cenário Artillery

No `tests/artillery/saleor-test.yml`, adicione em `scenarios`:

```yaml
- name: "Meu cenário"
  weight: 2
  flow:
    - post:
        url: "/graphql/"
        json:
          query: "{ ... }"
```

---

## 📝 Notas

- O **storefront** é clonado automaticamente do repositório oficial do Saleor na primeira execução
- As **métricas do k6** são exportadas para o InfluxDB e ficam disponíveis no Grafana automaticamente
- O **Mailhog** captura todos os e-mails enviados pelo Saleor — útil para testar fluxos de cadastro e pedidos
- Em ambientes de CI/CD, use `docker compose --profile testing run --rm <ferramenta>` para executar testes isolados
