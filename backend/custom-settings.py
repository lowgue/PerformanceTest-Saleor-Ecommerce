# =============================================================================
# Saleor — Settings customizados para ambiente de testes
# Montado em: /app/saleor/custom_settings.py
# =============================================================================

# Desabilita cache de templates em desenvolvimento
TEMPLATES[0]["OPTIONS"]["loaders"] = [
    "django.template.loaders.filesystem.Loader",
    "django.template.loaders.app_directories.Loader",
]

# Logging detalhado para testes
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "formatters": {
        "verbose": {
            "format": "{levelname} {asctime} {module} {process:d} {thread:d} {message}",
            "style": "{",
        },
        "simple": {
            "format": "{levelname} {message}",
            "style": "{",
        },
    },
    "handlers": {
        "console": {
            "class": "logging.StreamHandler",
            "formatter": "simple",
        },
    },
    "root": {
        "handlers": ["console"],
        "level": "WARNING",
    },
    "loggers": {
        "django": {
            "handlers": ["console"],
            "level": "INFO",
            "propagate": False,
        },
        "saleor": {
            "handlers": ["console"],
            "level": "DEBUG",
            "propagate": False,
        },
    },
}

# CORS permissivo para ambiente de testes
CORS_ALLOW_ALL_ORIGINS = True
CORS_ALLOW_CREDENTIALS = True

# Desabilita rate limiting em testes
GRAPHQL_QUERY_MAX_COMPLEXITY = 0

# Aumenta timeout de queries para testes de stress
DATABASE_STATEMENT_TIMEOUT = 30000  # 30s em ms
