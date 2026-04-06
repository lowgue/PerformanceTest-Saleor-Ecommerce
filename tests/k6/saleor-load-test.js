// =============================================================================
// k6 — Testes de Carga para Saleor GraphQL API
// =============================================================================
// Uso:
//   docker compose run --rm k6 run /scripts/saleor-load-test.js
//   SCENARIO=smoke docker compose run --rm k6 run /scripts/saleor-load-test.js
// =============================================================================

import http from "k6/http";
import { check, sleep, group } from "k6";
import { Counter, Rate, Trend, Gauge } from "k6/metrics";
import { randomItem, randomIntBetween } from "https://jslib.k6.io/k6-utils/1.4.0/index.js";

// =============================================================================
// Métricas customizadas
// =============================================================================
const graphqlErrors  = new Counter("graphql_errors");
const authSuccess    = new Rate("auth_success_rate");
const productsLoaded = new Rate("products_loaded_rate");
const checkoutTime   = new Trend("checkout_duration_ms");
const activeUsers    = new Gauge("active_users");

// =============================================================================
// Configuração dos cenários
// =============================================================================
const BASE_URL    = __ENV.BASE_URL    || "http://saleor-api:8000";
const GRAPHQL_URL = `${BASE_URL}/graphql/`;
const SCENARIO    = __ENV.SCENARIO    || "load";

const scenarios = {
  // Smoke test — verifica se a API responde
  smoke: {
    executor: "constant-vus",
    vus: 1,
    duration: "1m",
  },

  // Load test — carga normal esperada
  load: {
    executor: "ramping-vus",
    startVUs: 0,
    stages: [
      { duration: "2m", target: 20 },   // Ramp up
      { duration: "5m", target: 20 },   // Sustentado
      { duration: "2m", target: 50 },   // Pico
      { duration: "2m", target: 20 },   // Estabilização
      { duration: "2m", target: 0  },   // Ramp down
    ],
  },

  // Stress test — além da capacidade normal
  stress: {
    executor: "ramping-vus",
    startVUs: 0,
    stages: [
      { duration: "3m", target: 50  },
      { duration: "5m", target: 100 },
      { duration: "3m", target: 200 },
      { duration: "3m", target: 0   },
    ],
  },

  // Spike test — pico repentino
  spike: {
    executor: "ramping-vus",
    startVUs: 0,
    stages: [
      { duration: "30s", target: 5   },
      { duration: "10s", target: 200 },   // Spike!
      { duration: "3m",  target: 200 },
      { duration: "30s", target: 5   },
      { duration: "30s", target: 0   },
    ],
  },

  // Soak test — carga sustentada longa
  soak: {
    executor: "constant-vus",
    vus: 20,
    duration: "30m",
  },
};

export const options = {
  scenarios: {
    default: scenarios[SCENARIO],
  },
  thresholds: {
    // 95% das requisições abaixo de 2s
    http_req_duration: ["p(95)<2000", "p(99)<5000"],
    // Taxa de erros HTTP abaixo de 5%
    http_req_failed: ["rate<0.05"],
    // Métricas customizadas
    auth_success_rate:    ["rate>0.95"],
    products_loaded_rate: ["rate>0.98"],
    graphql_errors:       ["count<10"],
  },
  // Configuração de saída para InfluxDB
  ext: {
    loadimpact: {
      projectID: 1,
      name: `Saleor Load Test — ${SCENARIO}`,
    },
  },
};

// =============================================================================
// Queries GraphQL
// =============================================================================
const QUERIES = {
  products: `
    query Products($first: Int!, $channel: String!) {
      products(first: $first, channel: $channel) {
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
            thumbnail { url }
          }
        }
        pageInfo {
          hasNextPage
          endCursor
        }
      }
    }
  `,

  productDetail: `
    query Product($slug: String!, $channel: String!) {
      product(slug: $slug, channel: $channel) {
        id
        name
        description
        variants {
          id
          name
          sku
          pricing {
            price { gross { amount currency } }
          }
          quantityAvailable
        }
        images { url }
        category { name }
      }
    }
  `,

  categories: `
    query Categories {
      categories(first: 20) {
        edges {
          node {
            id
            name
            slug
            level
          }
        }
      }
    }
  `,

  createToken: `
    mutation TokenCreate($email: String!, $password: String!) {
      tokenCreate(email: $email, password: $password) {
        token
        refreshToken
        errors { field message code }
        user { id email }
      }
    }
  `,

  checkoutCreate: `
    mutation CheckoutCreate($input: CheckoutCreateInput!) {
      checkoutCreate(input: $input) {
        checkout {
          id
          token
          totalPrice { gross { amount currency } }
        }
        errors { field message code }
      }
    }
  `,

  checkoutAddLine: `
    mutation CheckoutLinesAdd($checkoutId: ID!, $lines: [CheckoutLineInput!]!) {
      checkoutLinesAdd(id: $checkoutId, lines: $lines) {
        checkout {
          id
          lines {
            id
            quantity
            variant { name }
          }
          totalPrice { gross { amount currency } }
        }
        errors { field message code }
      }
    }
  `,
};

// =============================================================================
// Helpers
// =============================================================================
function graphqlRequest(query, variables = {}, authToken = null) {
  const headers = {
    "Content-Type": "application/json",
    "Accept": "application/json",
  };
  if (authToken) {
    headers["Authorization"] = `Bearer ${authToken}`;
  }

  const payload = JSON.stringify({ query, variables });
  const response = http.post(GRAPHQL_URL, payload, { headers });

  // Verifica erros GraphQL
  if (response.status === 200) {
    try {
      const body = JSON.parse(response.body);
      if (body.errors && body.errors.length > 0) {
        graphqlErrors.add(1);
        console.error(`GraphQL error: ${JSON.stringify(body.errors)}`);
      }
    } catch (e) {
      graphqlErrors.add(1);
    }
  }

  return response;
}

function checkResponse(response, name) {
  return check(response, {
    [`${name}: status 200`]: (r) => r.status === 200,
    [`${name}: sem erro HTTP`]: (r) => r.status !== 0,
    [`${name}: resposta em tempo`]: (r) => r.timings.duration < 5000,
    [`${name}: corpo não vazio`]: (r) => r.body && r.body.length > 0,
  });
}

// =============================================================================
// Cenário principal (executado por cada VU)
// =============================================================================
export default function () {
  activeUsers.add(1);

  // -------------------------------------------------------------------------
  // Grupo 1: Navegação de produtos (cenário mais comum — ~60% do tráfego)
  // -------------------------------------------------------------------------
  group("Navegação de produtos", () => {
    // Lista produtos
    const productsResp = graphqlRequest(QUERIES.products, {
      first: 12,
      channel: "default-channel",
    });

    const ok = checkResponse(productsResp, "Lista de produtos");
    productsLoaded.add(ok);

    if (ok && productsResp.status === 200) {
      try {
        const data = JSON.parse(productsResp.body);
        const products = data?.data?.products?.edges || [];

        if (products.length > 0) {
          // Visita um produto aleatório
          const randomProduct = randomItem(products);
          sleep(randomIntBetween(1, 3));

          const detailResp = graphqlRequest(QUERIES.productDetail, {
            slug: randomProduct.node.slug,
            channel: "default-channel",
          });
          checkResponse(detailResp, "Detalhe do produto");
        }
      } catch (e) {
        graphqlErrors.add(1);
      }
    }

    sleep(randomIntBetween(1, 2));
  });

  // -------------------------------------------------------------------------
  // Grupo 2: Navegação de categorias
  // -------------------------------------------------------------------------
  group("Categorias", () => {
    const resp = graphqlRequest(QUERIES.categories);
    checkResponse(resp, "Lista de categorias");
    sleep(randomIntBetween(1, 2));
  });

  // -------------------------------------------------------------------------
  // Grupo 3: Autenticação + Checkout (cenário de conversão — ~20% do tráfego)
  // -------------------------------------------------------------------------
  if (Math.random() < 0.20) {
    group("Fluxo de compra", () => {
      const startTime = Date.now();

      // Autenticação
      const authResp = graphqlRequest(QUERIES.createToken, {
        email: "admin@example.com",
        password: "admin",
      });

      let token = null;
      const authOk = checkResponse(authResp, "Autenticação");
      authSuccess.add(authOk);

      if (authOk) {
        try {
          const authData = JSON.parse(authResp.body);
          token = authData?.data?.tokenCreate?.token;
        } catch (e) {}
      }

      sleep(1);

      if (token) {
        // Cria checkout
        const checkoutResp = graphqlRequest(
          QUERIES.checkoutCreate,
          {
            input: {
              channel: "default-channel",
              email: "test@example.com",
              lines: [],
            },
          },
          token
        );

        const checkoutOk = checkResponse(checkoutResp, "Criar checkout");

        if (checkoutOk) {
          try {
            const checkoutData = JSON.parse(checkoutResp.body);
            const checkoutId = checkoutData?.data?.checkoutCreate?.checkout?.id;

            if (checkoutId) {
              sleep(2);

              // Adiciona linha ao checkout
              const addLineResp = graphqlRequest(
                QUERIES.checkoutAddLine,
                {
                  checkoutId,
                  lines: [{ variantId: "PLACEHOLDER_ID", quantity: 1 }],
                },
                token
              );
              checkResponse(addLineResp, "Adicionar item ao checkout");
            }
          } catch (e) {}
        }
      }

      checkoutTime.add(Date.now() - startTime);
      sleep(randomIntBetween(2, 5));
    });
  }

  // Pausa entre iterações (simula tempo de leitura do usuário)
  sleep(randomIntBetween(1, 3));
}

// =============================================================================
// Teardown — executado após todos os VUs terminarem
// =============================================================================
export function teardown(data) {
  console.log("Teste k6 finalizado.");
  console.log(`Total de erros GraphQL: ${graphqlErrors.name}`);
}
