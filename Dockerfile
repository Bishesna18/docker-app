FROM python:3.9-slim
WORKDIR /app 
RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc pkg-config libmariadb-dev-compat \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt .
RUN pip install mysqlclient
RUN pip install -r requirements.txt
COPY . .
EXPOSE 7000
CMD ["python","app.py"]
