# =============================================================================
# Locust — Testes de carga para Saleor GraphQL API
# =============================================================================
# Uso:
#   docker compose --profile testing up locust
#   Acesse: http://localhost:8089
# =============================================================================

import json
import random
import logging
from locust import HttpUser, task, between, events
from locust.contrib.fasthttp import FastHttpUser

logger = logging.getLogger(__name__)

# =============================================================================
# Queries GraphQL reutilizáveis
# =============================================================================
QUERIES = {
    "products": """
        query Products($first: Int!, $channel: String!) {
          products(first: $first, channel: $channel) {
            edges {
              node { id name slug }
            }
            pageInfo { hasNextPage endCursor }
          }
        }
    """,

    "product_detail": """
        query Product($slug: String!, $channel: String!) {
          product(slug: $slug, channel: $channel) {
            id name description
            variants {
              id name sku
              pricing { price { gross { amount currency } } }
              quantityAvailable
            }
          }
        }
    """,

    "categories": """
        query {
          categories(first: 20) {
            edges {
              node { id name slug level }
            }
          }
        }
    """,

    "token_create": """
        mutation TokenCreate($email: String!, $password: String!) {
          tokenCreate(email: $email, password: $password) {
            token refreshToken
            errors { field message }
            user { id email }
          }
        }
    """,

    "checkout_create": """
        mutation CheckoutCreate($input: CheckoutCreateInput!) {
          checkoutCreate(input: $input) {
            checkout { id token totalPrice { gross { amount currency } } }
            errors { field message }
          }
        }
    """,

    "shop_info": """
        query {
          shop {
            name
            description
            defaultCountry { code country }
            languages { code language }
          }
        }
    """,

    "me": """
        query {
          me {
            id email firstName lastName
            orders(first: 5) {
              edges {
                node { id number status created }
              }
            }
          }
        }
    """,
}


# =============================================================================
# Helper de GraphQL
# =============================================================================
class GraphQLMixin:
    """Mixin com helper para chamadas GraphQL."""

    def graphql(self, query_name: str, variables: dict = None, token: str = None, name: str = None):
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"

        payload = json.dumps({
            "query": QUERIES[query_name],
            "variables": variables or {},
        })

        with self.client.post(
            "/graphql/",
            data=payload,
            headers=headers,
            name=name or f"GraphQL: {query_name}",
            catch_response=True,
        ) as response:
            if response.status_code != 200:
                response.failure(f"HTTP {response.status_code}")
                return None

            try:
                data = response.json()
                if "errors" in data:
                    response.failure(f"GraphQL error: {data['errors']}")
                    return None
                response.success()
                return data.get("data")
            except Exception as e:
                response.failure(f"JSON parse error: {e}")
                return None


# =============================================================================
# Usuário anônimo — Navegação de loja
# =============================================================================
class AnonymousShopperUser(GraphQLMixin, HttpUser):
    """Simula um visitante navegando pela loja sem estar logado."""

    weight = 60  # 60% do tráfego
    wait_time = between(2, 5)

    # Cache simples de slugs de produtos para reutilização
    _product_slugs = []

    @task(5)
    def browse_products(self):
        """Navega pela lista de produtos."""
        data = self.graphql(
            "products",
            variables={"first": 12, "channel": "default-channel"},
            name="Lista produtos",
        )

        if data and data.get("products", {}).get("edges"):
            slugs = [
                edge["node"]["slug"]
                for edge in data["products"]["edges"]
                if edge.get("node", {}).get("slug")
            ]
            AnonymousShopperUser._product_slugs.extend(slugs)
            # Mantém lista pequena
            AnonymousShopperUser._product_slugs = AnonymousShopperUser._product_slugs[-50:]

    @task(3)
    def view_product_detail(self):
        """Visualiza detalhe de um produto."""
        slugs = AnonymousShopperUser._product_slugs
        if not slugs:
            self.browse_products()
            return

        slug = random.choice(slugs)
        self.graphql(
            "product_detail",
            variables={"slug": slug, "channel": "default-channel"},
            name="Detalhe produto",
        )

    @task(2)
    def browse_categories(self):
        """Navega pelas categorias."""
        self.graphql("categories", name="Categorias")

    @task(1)
    def view_shop_info(self):
        """Carrega informações gerais da loja."""
        self.graphql("shop_info", name="Info da loja")


# =============================================================================
# Usuário autenticado — Checkout completo
# =============================================================================
class AuthenticatedShopperUser(GraphQLMixin, HttpUser):
    """Simula um cliente logado fazendo compras."""

    weight = 30  # 30% do tráfego
    wait_time = between(3, 8)

    def on_start(self):
        """Faz login ao iniciar o usuário virtual."""
        self.token = None
        self._authenticate()

    def _authenticate(self):
        """Autentica e armazena o token JWT."""
        data = self.graphql(
            "token_create",
            variables={
                "email": "admin@example.com",
                "password": "admin",
            },
            name="Login",
        )

        if data and data.get("tokenCreate", {}).get("token"):
            self.token = data["tokenCreate"]["token"]
            logger.info("Autenticação bem-sucedida.")
        else:
            logger.warning("Falha na autenticação.")

    @task(3)
    def browse_authenticated(self):
        """Navega como usuário autenticado."""
        self.graphql(
            "products",
            variables={"first": 12, "channel": "default-channel"},
            token=self.token,
            name="[Auth] Lista produtos",
        )

    @task(2)
    def view_my_profile(self):
        """Visualiza perfil do usuário."""
        if self.token:
            self.graphql("me", token=self.token, name="[Auth] Meu perfil")

    @task(1)
    def create_checkout(self):
        """Inicia um processo de checkout."""
        if not self.token:
            self._authenticate()
            return

        data = self.graphql(
            "checkout_create",
            variables={
                "input": {
                    "channel": "default-channel",
                    "email": "test@example.com",
                    "lines": [],
                }
            },
            token=self.token,
            name="[Auth] Criar checkout",
        )

        if data and data.get("checkoutCreate", {}).get("checkout"):
            logger.debug(f"Checkout criado: {data['checkoutCreate']['checkout']['id']}")


# =============================================================================
# Bot de monitoramento — Health checks
# =============================================================================
class HealthCheckUser(GraphQLMixin, HttpUser):
    """Simula monitoramento contínuo — verifica saúde da API."""

    weight = 10  # 10% do tráfego
    wait_time = between(10, 30)

    @task
    def health_check(self):
        """Verifica endpoint de saúde."""
        with self.client.get(
            "/health/",
            name="Health check",
            catch_response=True,
        ) as response:
            if response.status_code == 200:
                response.success()
            else:
                response.failure(f"Health check falhou: {response.status_code}")

    @task
    def graphql_health(self):
        """Verifica se a API GraphQL responde."""
        self.graphql("shop_info", name="[Monitor] GraphQL health")


# =============================================================================
# Eventos — Coleta de métricas adicionais
# =============================================================================
@events.request.add_listener
def on_request(request_type, name, response_time, response_length, response, context, exception, **kwargs):
    """Log de requisições lentas (> 2 segundos)."""
    if response_time > 2000:
        logger.warning(
            f"Requisição lenta: {name} — {response_time:.0f}ms"
        )


@events.test_start.add_listener
def on_test_start(environment, **kwargs):
    logger.info("=" * 60)
    logger.info("Iniciando teste de carga Saleor com Locust")
    logger.info(f"Host: {environment.host}")
    logger.info("=" * 60)


@events.test_stop.add_listener
def on_test_stop(environment, **kwargs):
    logger.info("=" * 60)
    logger.info("Teste de carga finalizado.")
    stats = environment.stats
    logger.info(f"Total de requisições: {stats.total.num_requests}")
    logger.info(f"Total de falhas: {stats.total.num_failures}")
    logger.info(f"RPS médio: {stats.total.current_rps:.2f}")
    logger.info("=" * 60)
