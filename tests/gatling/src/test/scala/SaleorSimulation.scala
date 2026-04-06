package saleor

import io.gatling.core.Predef._
import io.gatling.http.Predef._
import scala.concurrent.duration._

// =============================================================================
// Gatling — Simulação de carga para Saleor GraphQL API
// =============================================================================
// Execute com: docker compose run --rm gatling
// Relatórios em: reports/gatling/
// =============================================================================
class SaleorSimulation extends Simulation {

  // ---------------------------------------------------------------------------
  // Configuração
  // ---------------------------------------------------------------------------
  val baseUrl = sys.env.getOrElse("BASE_URL", "http://saleor-api:8000")
  val graphqlUrl = s"$baseUrl/graphql/"

  val httpProtocol = http
    .baseUrl(baseUrl)
    .acceptHeader("application/json")
    .contentTypeHeader("application/json")
    .userAgentHeader("Gatling/SaleorLoadTest")
    .shareConnections

  // ---------------------------------------------------------------------------
  // Queries GraphQL
  // ---------------------------------------------------------------------------
  val queryProducts =
    """{
      "query": "query Products($first: Int!, $channel: String!) { products(first: $first, channel: $channel) { edges { node { id name slug } } } }",
      "variables": {"first": 12, "channel": "default-channel"}
    }"""

  val queryCategories =
    """{
      "query": "{ categories(first: 20) { edges { node { id name slug } } } }",
      "variables": {}
    }"""

  val queryShopInfo =
    """{
      "query": "{ shop { name defaultCountry { code } } }",
      "variables": {}
    }"""

  val mutationTokenCreate =
    """{
      "query": "mutation { tokenCreate(email: \"admin@example.com\", password: \"admin\") { token errors { field message } } }",
      "variables": {}
    }"""

  // ---------------------------------------------------------------------------
  // Cenários
  // ---------------------------------------------------------------------------

  // Cenário 1: Navegação de produtos (usuário anônimo)
  val browseProducts = scenario("Navegar produtos")
    .exec(
      http("Listar produtos")
        .post("/graphql/")
        .body(StringBody(queryProducts))
        .check(status.is(200))
        .check(jsonPath("$.data.products").exists)
    )
    .pause(1, 3)
    .exec(
      http("Listar categorias")
        .post("/graphql/")
        .body(StringBody(queryCategories))
        .check(status.is(200))
    )
    .pause(1, 2)
    .exec(
      http("Info da loja")
        .post("/graphql/")
        .body(StringBody(queryShopInfo))
        .check(status.is(200))
    )
    .pause(2, 5)

  // Cenário 2: Autenticação e listagem (usuário logado)
  val authenticatedBrowse = scenario("Usuário autenticado")
    .exec(
      http("Login")
        .post("/graphql/")
        .body(StringBody(mutationTokenCreate))
        .check(status.is(200))
        .check(jsonPath("$.data.tokenCreate.token").saveAs("authToken"))
    )
    .pause(1)
    .exec(
      http("[Auth] Listar produtos")
        .post("/graphql/")
        .body(StringBody(queryProducts))
        .header("Authorization", "Bearer #{authToken}")
        .check(status.is(200))
    )
    .pause(2, 4)

  // Cenário 3: Health check
  val healthCheck = scenario("Health check")
    .exec(
      http("Health endpoint")
        .get("/health/")
        .check(status.is(200))
    )
    .pause(10, 30)

  // ---------------------------------------------------------------------------
  // Configuração da simulação
  // ---------------------------------------------------------------------------
  setUp(
    // Navegação anônima — rampa de 0 a 50 usuários em 2 minutos
    browseProducts.inject(
      rampUsers(50).during(2.minutes),
      constantUsersPerSec(10).during(5.minutes),
    ),

    // Usuários autenticados — 10 usuários constantes
    authenticatedBrowse.inject(
      nothingFor(30.seconds),
      rampUsers(10).during(1.minute),
      constantUsersPerSec(3).during(4.minutes),
    ),

    // Health check — 1 usuário constante
    healthCheck.inject(
      constantUsersPerSec(1).during(6.minutes),
    ),
  )
  .protocols(httpProtocol)
  .assertions(
    // 95% das requisições abaixo de 2 segundos
    global.responseTime.percentile(95).lt(2000),
    // Taxa de sucesso acima de 95%
    global.successfulRequests.percent.gt(95),
    // Máximo de 5 requisições falhas por segundo
    global.failedRequests.percent.lt(5),
  )
}
