import os
from pathlib import Path
from dotenv import load_dotenv
import psycopg2
from psycopg2.extras import RealDictCursor


def load_env():
    """Load environment variables from .env in project root or current dir"""
    candidates = [
        Path(__file__).resolve().parents[1] / ".env",
        Path(__file__).resolve().parent / ".env",
    ]
    for p in candidates:
        if p.exists():
            load_dotenv(p)
            return
    load_dotenv()  # fallback to process env


def get_conn():
    """Create PostgreSQL connection from env variables"""
    return psycopg2.connect(
        dbname=os.getenv("POSTGRES_DB"),
        user=os.getenv("POSTGRES_USER"),
        password=os.getenv("POSTGRES_PASSWORD"),
        host=os.getenv("DB_HOST", "localhost"),  # default to localhost
        port=os.getenv("DB_PORT", 5432),        # default to 5432
    )


def main():
    load_env()
    print("Connecting to PostgreSQL...")
    with get_conn() as conn:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            # List available tables
            cur.execute(
                """
                SELECT table_schema, table_name
                FROM information_schema.tables
                WHERE table_schema IN ('public','sales')
                ORDER BY table_schema, table_name;
                """
            )
            print("\nTables available:")
            for row in cur.fetchall():
                print(f"- {row['table_schema']}.{row['table_name']}")

            # Insert a sample customer (idempotent on email)
            email = f"cli_user_{os.getpid()}@example.com"
            cur.execute(
                """
                INSERT INTO sales.customers (name, email)
                VALUES (%s, %s)
                ON CONFLICT (email) DO NOTHING
                RETURNING id;
                """,
                ("CLI User", email),
            )
            if cur.rowcount:
                new_id = cur.fetchone()["id"]
                print(f"\nInserted new customer id={new_id} ({email})")

            # Show latest customers
            cur.execute(
                "SELECT id, name, email, created_at FROM sales.customers ORDER BY id DESC LIMIT 5;"
            )
            rows = cur.fetchall()
            print("\nLatest customers:")
            for r in rows:
                print(f"{r['id']}: {r['name']} <{r['email']}> @ {r['created_at']}")

    print("\nDone.")


if __name__ == "__main__":
    main()
