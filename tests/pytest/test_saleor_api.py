# =============================================================================
# Pytest — Testes funcionais e de integração da API GraphQL Saleor
# =============================================================================
# Uso:
#   docker compose run --rm pytest
# =============================================================================

import pytest
import requests
import json
import os

# =============================================================================
# Configuração
# =============================================================================
API_URL    = os.getenv("SALEOR_API_URL", "http://saleor-api:8000/graphql/")
ADMIN_EMAIL = os.getenv("SALEOR_ADMIN_EMAIL", "admin@example.com")
ADMIN_PASS  = os.getenv("SALEOR_ADMIN_PASSWORD", "admin")
CHANNEL     = "default-channel"


# =============================================================================
# Fixtures
# =============================================================================
@pytest.fixture(scope="session")
def api_client():
    """Cliente HTTP para a API GraphQL."""
    session = requests.Session()
    session.headers.update({"Content-Type": "application/json"})
    return session


@pytest.fixture(scope="session")
def auth_token(api_client):
    """Obtém token de autenticação para testes autenticados."""
    query = """
        mutation TokenCreate($email: String!, $password: String!) {
          tokenCreate(email: $email, password: $password) {
            token
            errors { field message code }
          }
        }
    """
    response = api_client.post(API_URL, json={
        "query": query,
        "variables": {"email": ADMIN_EMAIL, "password": ADMIN_PASS},
    })
    data = response.json()
    token = data.get("data", {}).get("tokenCreate", {}).get("token")
    assert token, f"Falha na autenticação: {data}"
    return token


@pytest.fixture
def auth_client(api_client, auth_token):
    """Cliente HTTP autenticado."""
    session = requests.Session()
    session.headers.update({
        "Content-Type": "application/json",
        "Authorization": f"Bearer {auth_token}",
    })
    return session


def graphql(client, query, variables=None):
    """Helper para fazer requisições GraphQL."""
    response = client.post(API_URL, json={
        "query": query,
        "variables": variables or {},
    })
    assert response.status_code == 200, f"HTTP {response.status_code}: {response.text}"
    data = response.json()
    assert "errors" not in data, f"GraphQL errors: {data.get('errors')}"
    return data.get("data", {})


# =============================================================================
# Testes de saúde
# =============================================================================
class TestHealth:

    def test_api_is_up(self, api_client):
        """Verifica se a API está respondendo."""
        response = api_client.get(API_URL.replace("/graphql/", "/health/"))
        assert response.status_code == 200, "API não está respondendo"

    def test_graphql_endpoint_responds(self, api_client):
        """Verifica se o endpoint GraphQL aceita requisições."""
        response = api_client.post(API_URL, json={
            "query": "{ __typename }",
        })
        assert response.status_code == 200
        data = response.json()
        assert data.get("data", {}).get("__typename") == "Query"

    def test_shop_info(self, api_client):
        """Verifica informações básicas da loja."""
        data = graphql(api_client, """
            query {
              shop {
                name
                defaultCountry { code country }
              }
            }
        """)
        assert "shop" in data
        assert data["shop"]["name"] is not None


# =============================================================================
# Testes de produtos
# =============================================================================
class TestProducts:

    def test_list_products(self, api_client):
        """Lista produtos do canal padrão."""
        data = graphql(api_client, """
            query($channel: String!) {
              products(first: 10, channel: $channel) {
                edges {
                  node { id name slug }
                }
                totalCount
              }
            }
        """, variables={"channel": CHANNEL})

        assert "products" in data
        products = data["products"]
        assert "edges" in products
        assert isinstance(products["edges"], list)

    def test_product_has_required_fields(self, api_client):
        """Verifica se produtos têm todos os campos obrigatórios."""
        data = graphql(api_client, """
            query($channel: String!) {
              products(first: 5, channel: $channel) {
                edges {
                  node {
                    id
                    name
                    slug
                    pricing {
                      priceRange {
                        start { gross { amount currency } }
                      }
                    }
                  }
                }
              }
            }
        """, variables={"channel": CHANNEL})

        for edge in data["products"]["edges"]:
            product = edge["node"]
            assert product["id"], "Produto sem ID"
            assert product["name"], "Produto sem nome"
            assert product["slug"], "Produto sem slug"

    def test_product_detail_by_slug(self, api_client):
        """Busca produto por slug."""
        # Primeiro pega lista de slugs
        list_data = graphql(api_client, """
            query($channel: String!) {
              products(first: 1, channel: $channel) {
                edges { node { slug } }
              }
            }
        """, variables={"channel": CHANNEL})

        edges = list_data["products"]["edges"]
        if not edges:
            pytest.skip("Nenhum produto encontrado para teste")

        slug = edges[0]["node"]["slug"]

        # Busca pelo slug
        data = graphql(api_client, """
            query($slug: String!, $channel: String!) {
              product(slug: $slug, channel: $channel) {
                id name description
                variants { id name sku quantityAvailable }
                category { name }
              }
            }
        """, variables={"slug": slug, "channel": CHANNEL})

        assert data["product"] is not None
        assert data["product"]["id"] is not None


# =============================================================================
# Testes de categorias
# =============================================================================
class TestCategories:

    def test_list_categories(self, api_client):
        """Lista todas as categorias."""
        data = graphql(api_client, """
            query {
              categories(first: 50) {
                edges {
                  node { id name slug level }
                }
                totalCount
              }
            }
        """)

        assert "categories" in data
        assert isinstance(data["categories"]["edges"], list)

    def test_category_has_slug(self, api_client):
        """Verifica que categorias têm slugs únicos."""
        data = graphql(api_client, """
            query {
              categories(first: 50) {
                edges { node { slug } }
              }
            }
        """)

        slugs = [edge["node"]["slug"] for edge in data["categories"]["edges"]]
        assert len(slugs) == len(set(slugs)), "Slugs de categoria duplicados!"


# =============================================================================
# Testes de autenticação
# =============================================================================
class TestAuthentication:

    def test_valid_login(self, api_client):
        """Autentica com credenciais válidas."""
        data = graphql(api_client, """
            mutation($email: String!, $password: String!) {
              tokenCreate(email: $email, password: $password) {
                token
                refreshToken
                user { id email }
                errors { field message }
              }
            }
        """, variables={"email": ADMIN_EMAIL, "password": ADMIN_PASS})

        result = data["tokenCreate"]
        assert result["token"], "Token não retornado"
        assert result["user"]["email"] == ADMIN_EMAIL
        assert len(result["errors"]) == 0

    def test_invalid_login(self, api_client):
        """Rejeita credenciais inválidas."""
        data = graphql(api_client, """
            mutation($email: String!, $password: String!) {
              tokenCreate(email: $email, password: $password) {
                token
                errors { field message code }
              }
            }
        """, variables={"email": "wrong@example.com", "password": "wrongpass"})

        result = data["tokenCreate"]
        assert result["token"] is None, "Token não deveria ser retornado"
        assert len(result["errors"]) > 0, "Erros esperados para credenciais inválidas"

    def test_authenticated_me_query(self, auth_client):
        """Consulta perfil do usuário autenticado."""
        data = graphql(auth_client, """
            query {
              me {
                id
                email
                isActive
                isStaff
              }
            }
        """)

        assert data["me"] is not None
        assert data["me"]["email"] == ADMIN_EMAIL
        assert data["me"]["isActive"] is True

    def test_unauthenticated_me_query(self, api_client):
        """Consulta sem autenticação retorna None para me."""
        response = api_client.post(API_URL, json={"query": "{ me { id email } }"})
        data = response.json()
        assert data.get("data", {}).get("me") is None


# =============================================================================
# Testes de checkout
# =============================================================================
class TestCheckout:

    def test_create_checkout(self, auth_client):
        """Cria um checkout vazio."""
        data = graphql(auth_client, """
            mutation($input: CheckoutCreateInput!) {
              checkoutCreate(input: $input) {
                checkout {
                  id
                  token
                  totalPrice { gross { amount currency } }
                }
                errors { field message code }
              }
            }
        """, variables={
            "input": {
                "channel": CHANNEL,
                "email": "test@example.com",
                "lines": [],
            }
        })

        result = data["checkoutCreate"]
        assert len(result["errors"]) == 0, f"Erros ao criar checkout: {result['errors']}"
        assert result["checkout"]["id"], "Checkout sem ID"
        assert result["checkout"]["token"], "Checkout sem token"

    def test_checkout_total_is_zero_for_empty_cart(self, auth_client):
        """Checkout vazio tem total zero."""
        data = graphql(auth_client, """
            mutation($input: CheckoutCreateInput!) {
              checkoutCreate(input: $input) {
                checkout {
                  totalPrice { gross { amount currency } }
                }
                errors { field message }
              }
            }
        """, variables={
            "input": {
                "channel": CHANNEL,
                "email": "test@example.com",
                "lines": [],
            }
        })

        checkout = data["checkoutCreate"]["checkout"]
        assert checkout["totalPrice"]["gross"]["amount"] == 0.0


# =============================================================================
# Testes de canais
# =============================================================================
class TestChannels:

    def test_default_channel_exists(self, auth_client):
        """Verifica que o canal padrão existe."""
        data = graphql(auth_client, """
            query {
              channels {
                id
                name
                slug
                isActive
                currencyCode
              }
            }
        """)

        channels = data["channels"]
        slugs = [c["slug"] for c in channels]
        assert CHANNEL in slugs, f"Canal '{CHANNEL}' não encontrado. Disponíveis: {slugs}"

    def test_default_channel_is_active(self, auth_client):
        """Verifica que o canal padrão está ativo."""
        data = graphql(auth_client, """
            query {
              channels { slug isActive }
            }
        """)

        default = next((c for c in data["channels"] if c["slug"] == CHANNEL), None)
        assert default is not None
        assert default["isActive"] is True, "Canal padrão não está ativo"
