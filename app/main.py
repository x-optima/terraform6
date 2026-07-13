# app/main.py
#
# Web-приложение (задание 4).
# FastAPI + Managed MySQL: записывает IP и время каждого запроса в таблицу requests.
#
# Переменные окружения (задаёт Ansible на ВМ):
#   DB_HOST, DB_USER, DB_PASSWORD, DB_NAME

from datetime import datetime
import os
from contextlib import contextmanager, asynccontextmanager
from typing import Optional

import mysql.connector
from fastapi import FastAPI, Request, Depends, Header


# Параметры подключения к БД читаются из переменных окружения.
# Значения по умолчанию нужны для локального запуска и отладки.
db_host = os.environ.get("DB_HOST", "127.0.0.1")
db_user = os.environ.get("DB_USER", "app")
db_password = os.environ.get("DB_PASSWORD", "very_strong")
db_name = os.environ.get("DB_NAME", "example")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    Жизненный цикл FastAPI-приложения.

    На старте:
    - выводит служебное сообщение,
    - проверяет доступность БД,
    - при необходимости создаёт таблицу requests.

    На остановке:
    - выводит сообщение о завершении работы приложения.
    """
    print("Приложение запускается...")
    if ensure_table_exists():
        print("Соединение с БД установлено и таблица 'requests' готова к работе.")
    else:
        print("БД недоступна при старте. Таблица будет создана при первом запросе.")

    yield

    print("Приложение останавливается.")


# Создание экземпляра FastAPI-приложения.
app = FastAPI(
    title="Netology Final Project",
    description="FastAPI + Docker + Yandex Cloud MySQL",
    version="1.0.0",
    lifespan=lifespan,
)


@contextmanager
def get_db_connection():
    """
    Контекстный менеджер для работы с MySQL-соединением.

    Открывает соединение перед использованием и гарантированно
    закрывает его после завершения работы.
    """
    db = None
    try:
        db = mysql.connector.connect(
            host=db_host,
            user=db_user,
            password=db_password,
            database=db_name,
        )
        yield db
    finally:
        if db is not None and db.is_connected():
            db.close()


def ensure_table_exists():
    """
    Создаёт таблицу requests, если она ещё не существует.

    Возвращает:
    - True, если таблица доступна или успешно создана,
    - False, если БД недоступна или произошла ошибка.
    """
    try:
        with get_db_connection() as db:
            cursor = db.cursor()
            create_table_query = f"""
            CREATE TABLE IF NOT EXISTS {db_name}.requests (
                id INT AUTO_INCREMENT PRIMARY KEY,
                request_date DATETIME,
                request_ip VARCHAR(255)
            )
            """
            cursor.execute(create_table_query)
            db.commit()
            cursor.close()
            return True
    except mysql.connector.Error as err:
        print(f"Ошибка при создании таблицы: {err}")
        return False


def get_client_ip(x_real_ip: Optional[str] = Header(None)):
    """
    Возвращает IP-адрес клиента из заголовка X-Real-IP.

    Подход удобен, если приложение работает за reverse proxy.
    При прямом доступе к приложению заголовок может отсутствовать.
    """
    return x_real_ip


@app.get("/")
def index(request: Request, ip_address: Optional[str] = Depends(get_client_ip)):
    """
    Главный endpoint приложения.

    При обращении:
    - получает текущее время,
    - записывает IP и timestamp в таблицу requests,
    - возвращает текстовый ответ.
    """
    final_ip = ip_address

    now = datetime.now()
    current_time = now.strftime("%Y-%m-%d %H:%M:%S")

    try:
        with get_db_connection() as db:
            cursor = db.cursor()
            query = "INSERT INTO requests (request_date, request_ip) VALUES (%s, %s)"
            values = (current_time, final_ip)
            cursor.execute(query, values)
            db.commit()
            cursor.close()
    except mysql.connector.Error:
        # Если таблица ещё не создана, пробуем создать её
        # и повторяем вставку записи.
        ensure_table_exists()
        with get_db_connection() as db:
            cursor = db.cursor()
            query = "INSERT INTO requests (request_date, request_ip) VALUES (%s, %s)"
            values = (current_time, final_ip)
            cursor.execute(query, values)
            db.commit()
            cursor.close()

    if final_ip is None:
        ip_display = "отправьте запрос на порт 80: curl http://<vm-ip>/"
    else:
        ip_display = final_ip

    return f"TIME: {current_time}, IP: {ip_display}"


@app.get("/health")
def health():
    """
    Простой endpoint для проверки доступности приложения.
    """
    return {"status": "ok"}


@app.get("/requests")
def get_requests():
    """
    Возвращает список последних 50 записей из таблицы requests.

    Если таблица ещё не существует, пытается создать её
    и возвращает пустой результат.
    """
    try:
        with get_db_connection() as db:
            cursor = db.cursor()
            query = "SELECT id, request_date, request_ip FROM requests ORDER BY id DESC LIMIT 50"
            cursor.execute(query)
            records = cursor.fetchall()
            cursor.close()

            result = []
            for record in records:
                result.append(
                    {
                        "id": record[0],
                        "request_date": record[1].strftime("%Y-%m-%d %H:%M:%S")
                        if record[1]
                        else None,
                        "request_ip": record[2],
                    }
                )

            return {"total_records": len(result), "records": result}
    except mysql.connector.Error:
        ensure_table_exists()
        return {"total_records": 0, "records": []}