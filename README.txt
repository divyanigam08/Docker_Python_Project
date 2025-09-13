#  Postgres + pgAdmin + Python (Dockerized)

A Dockerized setup with **PostgreSQL**, **pgAdmin**, and a sample **Python client** to connect and query the database.  

---

##  Features
- PostgreSQL 16 database container
- pgAdmin 4 for database management (web UI)
- Auto-initialize schema + seed data with `init.sql`
- Python script to connect and fetch data
- Environment variables managed via `.env`
- Docker volumes for persistent data

---

##  Project Structure

postgres_docker_python_pgadmin/
├─ app/
│ ├─ app.py # Sample Python script to connect & fetch data
│ └─ requirements.txt # Python dependencies
├─ db/
│ └─ init/
│ └─ init.sql # Database schema + seed data (auto executed at startup)
├─ .env.example # Example environment variables
├─ docker-compose.yml # Multi-container setup
├─ .gitignore
└─ README.md


---


##  Quickstart

1. **Install prerequisites**
   - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
   - [VS Code](https://code.visualstudio.com/) with Python 3.9+ installed

2. **Start containers**
   ```bash
   docker compose up -d
   ```

3. **Open pgAdmin**

   - Visit http://localhost:5050

   - Login with credentials from .env

   - Register a new server:

