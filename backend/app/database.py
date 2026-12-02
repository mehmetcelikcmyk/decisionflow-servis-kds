import json
import sqlite3
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path
from typing import Dict, Iterator, List, Optional

from .models import Hospital, NotificationItem, School, Student

BASE_DIR = Path(__file__).resolve().parents[2]
DATA_PATH = BASE_DIR / "data" / "gaziantep_seed.json"
DB_PATH = BASE_DIR / "backend" / "decisionflow.db"


@contextmanager
def get_connection() -> Iterator[sqlite3.Connection]:
    """SQLite veritabani baglantisini guvenli islem blogu ile yonetir."""
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db() -> Dict[str, object]:
    """Tablolari olusturur ve veritabani bossa Gaziantep baslangic verisini yukler."""
    if not DATA_PATH.exists():
        raise FileNotFoundError(f"Baslangic veri seti bulunamadi: {DATA_PATH}")

    with DATA_PATH.open("r", encoding="utf-8") as f:
        seed = json.load(f)

    with get_connection() as conn:
        cur = conn.cursor()
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS school (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                name TEXT NOT NULL,
                address TEXT NOT NULL,
                lat REAL NOT NULL,
                lng REAL NOT NULL
            )
            """
        )
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS students (
                id INTEGER PRIMARY KEY,
                name TEXT NOT NULL,
                stop_name TEXT NOT NULL,
                lat REAL NOT NULL,
                lng REAL NOT NULL,
                attending INTEGER NOT NULL DEFAULT 1
            )
            """
        )
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS hospitals (
                id INTEGER PRIMARY KEY,
                name TEXT NOT NULL,
                district TEXT NOT NULL,
                lat REAL NOT NULL,
                lng REAL NOT NULL,
                pediatric_er_score REAL NOT NULL,
                trauma_score REAL NOT NULL,
                allergy_score REAL NOT NULL,
                fever_score REAL NOT NULL,
                occupancy_percent REAL NOT NULL
            )
            """
        )
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS notifications (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp TEXT NOT NULL,
                target TEXT NOT NULL,
                category TEXT NOT NULL,
                message TEXT NOT NULL
            )
            """
        )
        cur.execute(
            """
            CREATE TABLE IF NOT EXISTS emergency_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp TEXT NOT NULL,
                emergency_type TEXT NOT NULL,
                recommended_hospital TEXT NOT NULL,
                topsis_score REAL NOT NULL,
                eta_min REAL NOT NULL
            )
            """
        )

        # Okul verisi yoksa ekle
        if cur.execute("SELECT COUNT(*) FROM school").fetchone()[0] == 0:
            sc = seed["school"]
            cur.execute(
                "INSERT INTO school (id, name, address, lat, lng) VALUES (1, ?, ?, ?, ?)",
                (sc["name"], sc["address"], sc["lat"], sc["lng"]),
            )

        # Ogrenciler yoksa ekle
        if cur.execute("SELECT COUNT(*) FROM students").fetchone()[0] == 0:
            for st in seed["students"]:
                cur.execute(
                    """
                    INSERT INTO students (id, name, stop_name, lat, lng, attending)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (
                        st["id"],
                        st["name"],
                        st["stop_name"],
                        st["lat"],
                        st["lng"],
                        1 if st.get("attending", True) else 0,
                    ),
                )

        # Hastaneler yoksa ekle
        if cur.execute("SELECT COUNT(*) FROM hospitals").fetchone()[0] == 0:
            for h in seed["hospitals"]:
                cur.execute(
                    """
                    INSERT INTO hospitals (
                        id, name, district, lat, lng,
                        pediatric_er_score, trauma_score, allergy_score, fever_score, occupancy_percent
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        h["id"],
                        h["name"],
                        h["district"],
                        h["lat"],
                        h["lng"],
                        h["pediatric_er_score"],
                        h["trauma_score"],
                        h["allergy_score"],
                        h["fever_score"],
                        h["occupancy_percent"],
                    ),
                )

        # Ilk bildirim yoksa ekle
        if cur.execute("SELECT COUNT(*) FROM notifications").fetchone()[0] == 0:
            cur.execute(
                """
                INSERT INTO notifications (timestamp, target, category, message)
                VALUES (?, ?, ?, ?)
                """,
                (
                    datetime.now().strftime("%H:%M"),
                    "okul_yonetimi",
                    "rota_degisimi",
                    "Sabah servisi başlangıç rotası 12 öğrenci için oluşturuldu.",
                ),
            )

    return {
        "city": seed.get("city", "Gaziantep"),
        "default_bus_location": seed["default_bus_location"],
    }


def get_school() -> School:
    with get_connection() as conn:
        row = conn.execute("SELECT name, address, lat, lng FROM school WHERE id = 1").fetchone()
    if row is None:
        raise RuntimeError("Okul verisi veritabaninda bulunamadi.")
    return School(**dict(row))


def list_students() -> List[Student]:
    with get_connection() as conn:
        rows = conn.execute(
            "SELECT id, name, stop_name, lat, lng, attending FROM students ORDER BY id ASC"
        ).fetchall()
    return [
        Student(
            id=r["id"],
            name=r["name"],
            stop_name=r["stop_name"],
            lat=r["lat"],
            lng=r["lng"],
            attending=bool(r["attending"]),
        )
        for r in rows
    ]


def update_student_attendance(student_id: int, attending: bool) -> Optional[Student]:
    with get_connection() as conn:
        cur = conn.execute(
            "UPDATE students SET attending = ? WHERE id = ?",
            (1 if attending else 0, student_id),
        )
        if cur.rowcount == 0:
            return None
        row = conn.execute(
            "SELECT id, name, stop_name, lat, lng, attending FROM students WHERE id = ?",
            (student_id,),
        ).fetchone()
    return Student(
        id=row["id"],
        name=row["name"],
        stop_name=row["stop_name"],
        lat=row["lat"],
        lng=row["lng"],
        attending=bool(row["attending"]),
    )


def list_hospitals() -> List[Hospital]:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, name, district, lat, lng,
                   pediatric_er_score, trauma_score, allergy_score, fever_score, occupancy_percent
            FROM hospitals
            ORDER BY id ASC
            """
        ).fetchall()
    return [Hospital(**dict(r)) for r in rows]


def list_notifications(limit: int = 50) -> List[NotificationItem]:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, timestamp, target, category, message
            FROM notifications
            ORDER BY id DESC
            LIMIT ?
            """,
            (limit,),
        ).fetchall()
    return [NotificationItem(**dict(r)) for r in rows]


def add_notification(target: str, category: str, message: str) -> NotificationItem:
    ts = datetime.now().strftime("%H:%M")
    with get_connection() as conn:
        cur = conn.execute(
            """
            INSERT INTO notifications (timestamp, target, category, message)
            VALUES (?, ?, ?, ?)
            """,
            (ts, target, category, message),
        )
        new_id = cur.lastrowid
    return NotificationItem(
        id=int(new_id),
        timestamp=ts,
        target=target,
        category=category,
        message=message,
    )


def add_emergency_log(
    emergency_type: str,
    recommended_hospital: str,
    topsis_score: float,
    eta_min: float,
) -> None:
    ts = datetime.now().strftime("%Y-%m-%d %H:%M")
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO emergency_logs (timestamp, emergency_type, recommended_hospital, topsis_score, eta_min)
            VALUES (?, ?, ?, ?, ?)
            """,
            (ts, emergency_type, recommended_hospital, topsis_score, eta_min),
        )


def list_emergency_logs(limit: int = 20) -> List[Dict[str, object]]:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, timestamp, emergency_type, recommended_hospital, topsis_score, eta_min
            FROM emergency_logs
            ORDER BY id DESC
            LIMIT ?
            """,
            (limit,),
        ).fetchall()
    return [dict(r) for r in rows]
