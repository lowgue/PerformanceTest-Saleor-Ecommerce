FROM python:3.12-slim

WORKDIR /tests

RUN pip install --no-cache-dir \
    pytest==7.4.4 \
    pytest-html==4.1.1 \
    pytest-xdist==3.5.0 \
    pytest-timeout==2.2.0 \
    requests==2.31.0 \
    python-dotenv==1.0.0

COPY . .

CMD ["pytest", "-v", "--html=/reports/report.html", "--self-contained-html", "-x"]
