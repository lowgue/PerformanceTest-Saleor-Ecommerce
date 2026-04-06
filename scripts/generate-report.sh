#!/bin/bash
# =============================================================================
# Gera relatório HTML consolidado de todos os testes
# =============================================================================

REPORTS_DIR="$(dirname "$0")/../reports"
OUTPUT="$REPORTS_DIR/index.html"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

mkdir -p "$REPORTS_DIR"

cat > "$OUTPUT" << EOF
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Saleor — Relatório de Testes</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
           background: #0f1117; color: #e2e8f0; min-height: 100vh; }
    header { background: linear-gradient(135deg, #1a1f2e, #0f1117);
             border-bottom: 1px solid #2d3748; padding: 2rem; }
    header h1 { font-size: 1.8rem; color: #7c3aed; margin-bottom: 0.25rem; }
    header p  { color: #718096; font-size: 0.9rem; }
    .container { max-width: 1200px; margin: 0 auto; padding: 2rem; }
    .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 1.5rem; margin-top: 2rem; }
    .card { background: #1a1f2e; border: 1px solid #2d3748; border-radius: 12px; padding: 1.5rem; transition: border-color 0.2s; }
    .card:hover { border-color: #7c3aed; }
    .card-header { display: flex; align-items: center; gap: 0.75rem; margin-bottom: 1rem; }
    .card-icon { width: 40px; height: 40px; border-radius: 8px; display: flex; align-items: center; justify-content: center; font-size: 1.2rem; }
    .card-title { font-size: 1.1rem; font-weight: 600; }
    .card-sub   { font-size: 0.8rem; color: #718096; }
    .btn { display: inline-block; padding: 0.6rem 1.2rem; border-radius: 8px; text-decoration: none;
           font-size: 0.875rem; font-weight: 500; transition: opacity 0.2s; }
    .btn:hover { opacity: 0.85; }
    .btn-purple { background: #7c3aed; color: white; }
    .btn-blue   { background: #3b82f6; color: white; }
    .btn-gray   { background: #374151; color: #d1d5db; }
    .services { margin-top: 3rem; }
    .services h2 { font-size: 1.2rem; margin-bottom: 1rem; color: #a0aec0; }
    .service-list { display: grid; grid-template-columns: repeat(auto-fill, minmax(220px, 1fr)); gap: 0.75rem; }
    .service-item { background: #1a1f2e; border: 1px solid #2d3748; border-radius: 8px; padding: 1rem; }
    .service-name { font-weight: 600; font-size: 0.9rem; }
    .service-url  { font-size: 0.8rem; color: #7c3aed; font-family: monospace; margin-top: 0.25rem; }
    .service-desc { font-size: 0.75rem; color: #718096; margin-top: 0.5rem; }
    .ts { color: #718096; font-size: 0.8rem; margin-top: 0.25rem; }
    .badge { display: inline-block; padding: 0.2rem 0.6rem; border-radius: 99px; font-size: 0.7rem; font-weight: 600; }
    .badge-green  { background: #064e3b; color: #34d399; }
    .badge-amber  { background: #451a03; color: #fbbf24; }
    .badge-purple { background: #2e1065; color: #a78bfa; }
  </style>
</head>
<body>
<header>
  <h1>⚡ Saleor Test Environment</h1>
  <p>Relatório consolidado gerado em: $TIMESTAMP</p>
</header>

<div class="container">
  <div class="grid">

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#1e1b4b">🚀</div>
        <div>
          <div class="card-title">k6</div>
          <div class="card-sub">Testes de carga modernos</div>
        </div>
      </div>
      <p class="ts">Relatório JSON + métricas no InfluxDB/Grafana</p>
      <br>
EOF

# Adiciona links para relatórios k6 se existirem
if [ -f "$REPORTS_DIR/k6/summary.json" ]; then
    echo '      <a class="btn btn-purple" href="k6/summary.json">Ver Resumo JSON</a>' >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#1a2744">🔬</div>
        <div>
          <div class="card-title">JMeter</div>
          <div class="card-sub">Testes de carga com GUI</div>
        </div>
      </div>
      <p class="ts">Relatório HTML detalhado com gráficos</p>
      <br>
EOF

if [ -d "$REPORTS_DIR/jmeter/report" ]; then
    echo '      <a class="btn btn-blue" href="jmeter/report/index.html">Abrir Relatório</a>' >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#1a2e1a">⚔️</div>
        <div>
          <div class="card-title">Gatling</div>
          <div class="card-sub">Simulações Scala DSL</div>
        </div>
      </div>
      <p class="ts">Relatório HTML com timelines e percentis</p>
      <br>
EOF

GATLING_REPORT=$(find "$REPORTS_DIR/gatling" -name "index.html" 2>/dev/null | head -1)
if [ -n "$GATLING_REPORT" ]; then
    REL_PATH="${GATLING_REPORT#$REPORTS_DIR/}"
    echo "      <a class=\"btn btn-purple\" href=\"$REL_PATH\">Abrir Relatório</a>" >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#2a1a0e">🦗</div>
        <div>
          <div class="card-title">Locust</div>
          <div class="card-sub">Load test em Python</div>
        </div>
      </div>
      <p class="ts">Relatório HTML com estatísticas por endpoint</p>
      <br>
EOF

if [ -f "$REPORTS_DIR/locust/report.html" ]; then
    echo '      <a class="btn btn-blue" href="locust/report.html">Abrir Relatório</a>' >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório — use: make test-locust</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#1a1a2e">💣</div>
        <div>
          <div class="card-title">Artillery</div>
          <div class="card-sub">Load test via YAML</div>
        </div>
      </div>
      <p class="ts">Relatório HTML com percentis e throughput</p>
      <br>
EOF

if [ -f "$REPORTS_DIR/artillery/report.html" ]; then
    echo '      <a class="btn btn-purple" href="artillery/report.html">Abrir Relatório</a>' >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

    <div class="card">
      <div class="card-header">
        <div class="card-icon" style="background:#0f2a1a">🧪</div>
        <div>
          <div class="card-title">Pytest</div>
          <div class="card-sub">Testes funcionais API</div>
        </div>
      </div>
      <p class="ts">Testes de integração e cobertura de funcionalidades</p>
      <br>
EOF

if [ -f "$REPORTS_DIR/pytest/report.html" ]; then
    echo '      <a class="btn btn-blue" href="pytest/report.html">Abrir Relatório</a>' >> "$OUTPUT"
else
    echo '      <span class="badge badge-amber">Sem relatório</span>' >> "$OUTPUT"
fi

cat >> "$OUTPUT" << 'EOF'
    </div>

  </div>

  <div class="services">
    <h2>Serviços disponíveis</h2>
    <div class="service-list">
      <div class="service-item">
        <div class="service-name">API GraphQL</div>
        <div class="service-url"><a href="http://localhost:8000/graphql/" style="color:inherit">localhost:8000/graphql/</a></div>
        <div class="service-desc">Endpoint principal Saleor</div>
      </div>
      <div class="service-item">
        <div class="service-name">Dashboard</div>
        <div class="service-url"><a href="http://localhost:9000" style="color:inherit">localhost:9000</a></div>
        <div class="service-desc">Painel de administração</div>
      </div>
      <div class="service-item">
        <div class="service-name">Storefront</div>
        <div class="service-url"><a href="http://localhost:3000" style="color:inherit">localhost:3000</a></div>
        <div class="service-desc">Loja virtual Next.js</div>
      </div>
      <div class="service-item">
        <div class="service-name">Grafana</div>
        <div class="service-url"><a href="http://localhost:3001" style="color:inherit">localhost:3001</a></div>
        <div class="service-desc">Dashboards — admin/admin</div>
      </div>
      <div class="service-item">
        <div class="service-name">Prometheus</div>
        <div class="service-url"><a href="http://localhost:9090" style="color:inherit">localhost:9090</a></div>
        <div class="service-desc">Métricas dos serviços</div>
      </div>
      <div class="service-item">
        <div class="service-name">Jaeger</div>
        <div class="service-url"><a href="http://localhost:16686" style="color:inherit">localhost:16686</a></div>
        <div class="service-desc">Rastreamento distribuído</div>
      </div>
      <div class="service-item">
        <div class="service-name">Mailhog</div>
        <div class="service-url"><a href="http://localhost:8025" style="color:inherit">localhost:8025</a></div>
        <div class="service-desc">Captura de e-mails</div>
      </div>
      <div class="service-item">
        <div class="service-name">Locust UI</div>
        <div class="service-url"><a href="http://localhost:8089" style="color:inherit">localhost:8089</a></div>
        <div class="service-desc">Interface web do Locust</div>
      </div>
    </div>
  </div>
</div>
</body>
</html>
EOF

echo "Relatório gerado: $OUTPUT"
