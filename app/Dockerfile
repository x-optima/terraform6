# app/Dockerfile
#
# Мультистейдж-сборка (задание 3):
#   builder — установка Python-зависимостей в venv
#   final   — минимальный runtime-образ с приложением
#
# Порт 5000 — внутри контейнера; снаружи 80:5000 задаёт Ansible (compose на ВМ).

# Stage 0: сборочный слой.
# Здесь создаётся виртуальное окружение Python и устанавливаются зависимости.
# Этот слой нужен для того, чтобы не тащить лишние инструменты в финальный образ.
FROM python:3.12-slim AS builder

# Рабочий каталог внутри контейнера.
WORKDIR /app

# Сначала копируем только requirements.txt,
# чтобы эффективнее использовать cache Docker при пересборке.
COPY requirements.txt .

# Создаём отдельное виртуальное окружение и устанавливаем зависимости приложения.
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
RUN pip install --no-cache-dir -r requirements.txt

# Stage 1: минимальный runtime-образ.
# В финальный образ копируются только готовое venv и исходный код приложения.
FROM python:3.12-slim AS final

# Рабочий каталог приложения.
WORKDIR /app

# Копируем зависимости из builder-стадии.
COPY --from=builder /opt/venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Копируем только основной исходный файл приложения.
COPY main.py .

# Документируем порт, на котором слушает приложение внутри контейнера.
EXPOSE 5000

# Команда запуска FastAPI-приложения через Uvicorn.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "5000"]