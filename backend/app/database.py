import json
import random
import re
import sqlite3
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path
from typing import Dict, Iterator, List, Optional, Tuple

from .models import (
    Coordinate,
    DriverRegisterRequest,
    Hospital,
    NotificationItem,
    ParentRegisterRequest,
    School,
    ServiceProfile,
    ServiceSettingsUpdateRequest,
    Student,
    StudentCreateRequest,
    StudentUpdateRequest,
)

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


def _digits_only(text: str) -> str:
    return re.sub(r"[^0-9]", "", text or "")


def _normalize_plate(text: str) -> str:
    return re.sub(r"\s+", "", (text or "")).upper()


def _normalize_invite_code(text: str) -> str:
    return re.sub(r"[^A-Z0-9]", "", (text or "").upper())


def _ensure_column(cur: sqlite3.Cursor, table: str, column: str, ddl: str) -> None:
    cols = {row[1] for row in cur.execute(f"PRAGMA table_info({table})").fetchall()}
    if column not in cols:
        cur.execute(f"ALTER TABLE {table} ADD COLUMN {column} {ddl}")


def _generate_unique_invite_code(cur: sqlite3.Cursor) -> str:
    for _ in range(40):
        code = f"GS-{random.randint(1000, 9999)}"
        exists = cur.execute(
            "SELECT 1 FROM services WHERE invite_code = ?", (code,)
        ).fetchone()
        if not exists:
            return code
    return f"GS-{random.randint(10000, 99999)}"


def init_db() -> Dict[str, object]:
    """Tablolari olusturur, eksik kolonlari ekler ve baslangic verisini yukler."""
    if not DATA_PATH.exists():
        raise FileNotFoundError(f"Baslangic veri seti bulunamadi {DATA_PATH}")

    with DATA_PATH.open("r", encoding="utf-8") as f:
        seed = json.load(f)

    default_bus = seed["default_bus_location"]
    default_school = seed["school"]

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
            CREATE TABLE IF NOT EXISTS services (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                invite_code TEXT UNIQUE NOT NULL,
                driver_name TEXT NOT NULL,
                plate TEXT UNIQUE NOT NULL,
                driver_phone TEXT NOT NULL,
                school_phone TEXT NOT NULL DEFAULT '0342 321 45 00',
                pin TEXT NOT NULL DEFAULT '1234',
                capacity INTEGER NOT NULL DEFAULT 16,
                school_name TEXT NOT NULL,
                school_address TEXT NOT NULL,
                school_lat REAL NOT NULL,
                school_lng REAL NOT NULL,
                bus_lat REAL NOT NULL,
                bus_lng REAL NOT NULL,
                gps_accuracy REAL,
                gps_speed_kmh REAL,
                gps_updated_at TEXT,
                is_trip_active INTEGER NOT NULL DEFAULT 0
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
                attending INTEGER NOT NULL DEFAULT 1,
                service_id INTEGER NOT NULL DEFAULT 1,
                student_code TEXT,
                parent_name TEXT,
                parent_phone TEXT,
                parent_pin TEXT NOT NULL DEFAULT '1234',
                boarded INTEGER NOT NULL DEFAULT 0,
                boarded_time TEXT,
                blood_type TEXT NOT NULL DEFAULT 'A Rh+',
                health_tags TEXT NOT NULL DEFAULT '[]',
                health_note TEXT NOT NULL DEFAULT '',
                emergency_contact_phone TEXT NOT NULL DEFAULT ''
            )
            """
        )
        # Eski veritabanlarinda eksik kolon varsa guvenle tamamla
        _ensure_column(cur, "students", "service_id", "INTEGER NOT NULL DEFAULT 1")
        _ensure_column(cur, "students", "student_code", "TEXT")
        _ensure_column(cur, "students", "parent_name", "TEXT")
        _ensure_column(cur, "students", "parent_phone", "TEXT")
        _ensure_column(cur, "students", "parent_pin", "TEXT NOT NULL DEFAULT '1234'")
        _ensure_column(cur, "students", "boarded", "INTEGER NOT NULL DEFAULT 0")
        _ensure_column(cur, "students", "boarded_time", "TEXT")
        _ensure_column(cur, "students", "blood_type", "TEXT NOT NULL DEFAULT 'A Rh+'")
        _ensure_column(cur, "students", "health_tags", "TEXT NOT NULL DEFAULT '[]'")
        _ensure_column(cur, "students", "health_note", "TEXT NOT NULL DEFAULT ''")
        _ensure_column(
            cur, "students", "emergency_contact_phone", "TEXT NOT NULL DEFAULT ''"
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
                message TEXT NOT NULL,
                student_id INTEGER,
                service_id INTEGER NOT NULL DEFAULT 1
            )
            """
        )
        _ensure_column(cur, "notifications", "student_id", "INTEGER")
        _ensure_column(cur, "notifications", "service_id", "INTEGER NOT NULL DEFAULT 1")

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

        if cur.execute("SELECT COUNT(*) FROM school").fetchone()[0] == 0:
            cur.execute(
                "INSERT INTO school (id, name, address, lat, lng) VALUES (1, ?, ?, ?, ?)",
                (
                    default_school["name"],
                    default_school["address"],
                    default_school["lat"],
                    default_school["lng"],
                ),
            )

        if cur.execute("SELECT COUNT(*) FROM services").fetchone()[0] == 0:
            cur.execute(
                """
                INSERT INTO services (
                    id, invite_code, driver_name, plate, driver_phone, school_phone,
                    pin, capacity, school_name, school_address, school_lat, school_lng,
                    bus_lat, bus_lng, is_trip_active
                )
                VALUES (1, 'GS-2742', 'Mehmet Kaya', '27 S 1042', '0532 410 27 00',
                        '0342 321 45 00', '1234', 16, ?, ?, ?, ?, ?, ?, 0)
                """,
                (
                    default_school["name"],
                    default_school["address"],
                    default_school["lat"],
                    default_school["lng"],
                    default_bus["lat"],
                    default_bus["lng"],
                ),
            )

        if cur.execute("SELECT COUNT(*) FROM students").fetchone()[0] == 0:
            for st in seed["students"]:
                sid = int(st["id"])
                blood = "A Rh+" if sid == 1 else ("0 Rh+" if sid == 2 else "B Rh+")
                tags = ["Alerji"] if sid == 1 else (["Astım"] if sid == 2 else [])
                note = (
                    "Fıstık alerjisi, çantasında EpiPen var"
                    if sid == 1
                    else ("İnhaler sprey yanında" if sid == 2 else "")
                )
                cur.execute(
                    """
                    INSERT INTO students (
                        id, name, stop_name, lat, lng, attending,
                        service_id, student_code, parent_name, parent_phone, parent_pin,
                        blood_type, health_tags, health_note, emergency_contact_phone
                    )
                    VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, ?, '1234', ?, ?, ?, ?)
                    """,
                    (
                        sid,
                        st["name"],
                        st["stop_name"],
                        st["lat"],
                        st["lng"],
                        1 if st.get("attending", True) else 0,
                        f"{1000 + sid}",
                        f"{st['name'].split()[-1]} Velisi",
                        f"0532 100 10 {sid:02d}",
                        blood,
                        json.dumps(tags, ensure_ascii=False),
                        note,
                        f"0533 210 10 {sid:02d}",
                    ),
                )
        else:
            # Mevcut satirlarda student_code veya parent_phone bos kalmissa doldur
            rows = cur.execute(
                "SELECT id, name, student_code, parent_phone, emergency_contact_phone FROM students"
            ).fetchall()
            for r in rows:
                sid = int(r["id"])
                code = r["student_code"] or f"{1000 + sid}"
                phone = r["parent_phone"] or f"0532 100 10 {sid:02d}"
                ephone = r["emergency_contact_phone"] or f"0533 210 10 {sid:02d}"
                cur.execute(
                    """
                    UPDATE students
                    SET student_code = ?, parent_phone = ?, emergency_contact_phone = ?
                    WHERE id = ?
                    """,
                    (code, phone, ephone, sid),
                )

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

        if cur.execute("SELECT COUNT(*) FROM notifications").fetchone()[0] == 0:
            cur.execute(
                """
                INSERT INTO notifications (timestamp, target, category, message, service_id)
                VALUES (?, ?, ?, ?, 1)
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
        "default_bus_location": default_bus,
    }


def _row_to_student(r: sqlite3.Row) -> Student:
    raw_tags = r["health_tags"]
    try:
        tags = json.loads(raw_tags) if raw_tags else []
    except Exception:
        tags = []
    sid = int(r["id"])
    return Student(
        id=sid,
        name=r["name"],
        stop_name=r["stop_name"],
        lat=float(r["lat"]),
        lng=float(r["lng"]),
        attending=bool(r["attending"]),
        service_id=int(r["service_id"] or 1),
        student_code=r["student_code"] or f"{1000 + sid}",
        parent_name=r["parent_name"],
        parent_phone=r["parent_phone"] or f"0532 100 10 {sid:02d}",
        boarded=bool(r["boarded"]),
        boarded_time=r["boarded_time"],
        blood_type=r["blood_type"] or "A Rh+",
        health_tags=[str(t) for t in tags],
        health_note=r["health_note"] or "",
        emergency_contact_phone=r["emergency_contact_phone"] or "",
    )


def _row_to_service(r: sqlite3.Row) -> ServiceProfile:
    return ServiceProfile(
        id=int(r["id"]),
        invite_code=r["invite_code"],
        driver_name=r["driver_name"],
        plate=r["plate"],
        driver_phone=r["driver_phone"],
        school_phone=r["school_phone"] or "0342 321 45 00",
        capacity=int(r["capacity"]),
        school=School(
            name=r["school_name"],
            address=r["school_address"],
            lat=float(r["school_lat"]),
            lng=float(r["school_lng"]),
        ),
        bus_location=Coordinate(lat=float(r["bus_lat"]), lng=float(r["bus_lng"])),
        gps_accuracy=float(r["gps_accuracy"]) if r["gps_accuracy"] is not None else None,
        gps_speed_kmh=(
            float(r["gps_speed_kmh"]) if r["gps_speed_kmh"] is not None else None
        ),
        gps_updated_at=r["gps_updated_at"],
        is_trip_active=bool(r["is_trip_active"]),
    )


def get_service(service_id: int = 1) -> ServiceProfile:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM services WHERE id = ?", (service_id,)
        ).fetchone()
        if row is None:
            row = conn.execute("SELECT * FROM services ORDER BY id ASC LIMIT 1").fetchone()
    if row is None:
        raise RuntimeError("Servis kaydi bulunamadi.")
    return _row_to_service(row)


def get_service_by_invite_code(invite_code: str) -> Optional[ServiceProfile]:
    norm = _normalize_invite_code(invite_code)
    if not norm:
        return None
    with get_connection() as conn:
        rows = conn.execute("SELECT * FROM services").fetchall()
    for r in rows:
        if _normalize_invite_code(r["invite_code"]) == norm:
            return _row_to_service(r)
    return None


def register_driver(req: DriverRegisterRequest) -> Tuple[ServiceProfile, List[Student]]:
    clean_plate = req.plate.strip().upper()
    norm_plate = _normalize_plate(clean_plate)
    with get_connection() as conn:
        cur = conn.cursor()
        existing = cur.execute("SELECT id, plate FROM services").fetchall()
        for row in existing:
            if _normalize_plate(row["plate"]) == norm_plate:
                raise ValueError("Bu plaka zaten sistemde kayıtlı.")

        invite_code = _generate_unique_invite_code(cur)
        cur.execute(
            """
            INSERT INTO services (
                invite_code, driver_name, plate, driver_phone, school_phone,
                pin, capacity, school_name, school_address, school_lat, school_lng,
                bus_lat, bus_lng, is_trip_active
            )
            VALUES (?, ?, ?, ?, '0342 321 45 00', ?, ?, ?, ?, ?, ?, ?, ?, 0)
            """,
            (
                invite_code,
                req.driver_name.strip(),
                clean_plate,
                req.driver_phone.strip(),
                req.pin.strip(),
                req.capacity,
                req.school.name,
                req.school.address,
                req.school.lat,
                req.school.lng,
                req.school.lat - 0.008,
                req.school.lng - 0.012,
            ),
        )
        new_id = int(cur.lastrowid)
        row = cur.execute("SELECT * FROM services WHERE id = ?", (new_id,)).fetchone()
    return _row_to_service(row), list_students(service_id=new_id)


def authenticate_driver(
    plate_or_phone: str, pin: str
) -> Optional[Tuple[ServiceProfile, List[Student]]]:
    q_plate = _normalize_plate(plate_or_phone)
    q_digits = _digits_only(plate_or_phone)
    with get_connection() as conn:
        rows = conn.execute("SELECT * FROM services").fetchall()

    matched_row = None
    for r in rows:
        row_plate = _normalize_plate(r["plate"])
        row_phone = _digits_only(r["driver_phone"])
        is_demo_alias = r["id"] == 1 and q_plate in {"SOFOR", "SOFOR1"}
        if row_plate == q_plate or is_demo_alias or (q_digits and row_phone == q_digits):
            matched_row = r
            break

    if matched_row is None:
        return None
    if str(matched_row["pin"]).strip() != pin.strip():
        raise PermissionError("Şifre hatalı.")

    service = _row_to_service(matched_row)
    return service, list_students(service_id=service.id)


def register_parent(req: ParentRegisterRequest) -> Tuple[Student, ServiceProfile]:
    service = get_service_by_invite_code(req.invite_code)
    if service is None:
        raise ValueError("Servis davet kodu geçersiz.")

    current_students = list_students(service_id=service.id)
    if len(current_students) >= service.capacity:
        raise ValueError("Bu servisin öğrenci kapasitesi dolu.")

    phone_digits = _digits_only(req.parent_phone)
    for st in current_students:
        if phone_digits and _digits_only(st.parent_phone or "") == phone_digits:
            raise ValueError("Bu telefon numarası serviste zaten kayıtlı.")

    with get_connection() as conn:
        cur = conn.cursor()
        max_id_row = cur.execute("SELECT COALESCE(MAX(id), 0) FROM students").fetchone()
        next_id = int(max_id_row[0]) + 1
        student_code = f"{1000 + next_id}"
        cur.execute(
            """
            INSERT INTO students (
                id, name, stop_name, lat, lng, attending,
                service_id, student_code, parent_name, parent_phone, parent_pin,
                boarded, blood_type, health_tags, health_note, emergency_contact_phone
            )
            VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?)
            """,
            (
                next_id,
                req.student_name.strip(),
                req.stop_name.strip(),
                req.lat,
                req.lng,
                service.id,
                student_code,
                req.parent_name.strip() or f"{req.student_name.strip()} Velisi",
                req.parent_phone.strip(),
                req.pin.strip(),
                req.blood_type,
                json.dumps(req.health_tags, ensure_ascii=False),
                req.health_note.strip(),
                req.emergency_contact_phone.strip() or req.parent_phone.strip(),
            ),
        )
        row = cur.execute("SELECT * FROM students WHERE id = ?", (next_id,)).fetchone()

    student = _row_to_student(row)
    add_notification(
        target="okul_yonetimi",
        category="rota_degisimi",
        message=f"{student.name} davet kodu ile {service.plate} servisine kaydoldu.",
        student_id=student.id,
        service_id=service.id,
    )
    return student, service


def authenticate_parent(
    phone_or_code: str, pin: str
) -> Optional[Tuple[Student, ServiceProfile]]:
    clean = phone_or_code.strip()
    digits = _digits_only(clean)
    with get_connection() as conn:
        rows = conn.execute("SELECT * FROM students ORDER BY id ASC").fetchall()

    matched_row = None
    for r in rows:
        sid = int(r["id"])
        code = (r["student_code"] or f"{1000 + sid}").strip()
        r_digits = _digits_only(r["parent_phone"] or "")
        if code == clean or (digits and len(digits) >= 7 and r_digits == digits):
            matched_row = r
            break

    if matched_row is None:
        return None

    expected_pin = str(matched_row["parent_pin"] or "1234").strip()
    if expected_pin != pin.strip():
        raise PermissionError("Şifre hatalı.")

    student = _row_to_student(matched_row)
    service = get_service(student.service_id)
    return student, service


def get_school(service_id: int = 1) -> School:
    with get_connection() as conn:
        svc = conn.execute(
            "SELECT school_name, school_address, school_lat, school_lng FROM services WHERE id = ?",
            (service_id,),
        ).fetchone()
        if svc is not None:
            return School(
                name=svc["school_name"],
                address=svc["school_address"],
                lat=float(svc["school_lat"]),
                lng=float(svc["school_lng"]),
            )
        row = conn.execute(
            "SELECT name, address, lat, lng FROM school WHERE id = 1"
        ).fetchone()
    if row is None:
        raise RuntimeError("Okul verisi veritabaninda bulunamadi.")
    return School(**dict(row))


def list_students(service_id: Optional[int] = None) -> List[Student]:
    with get_connection() as conn:
        if service_id is None:
            rows = conn.execute("SELECT * FROM students ORDER BY id ASC").fetchall()
        else:
            rows = conn.execute(
                "SELECT * FROM students WHERE service_id = ? ORDER BY id ASC",
                (service_id,),
            ).fetchall()
    return [_row_to_student(r) for r in rows]


def create_student(req: StudentCreateRequest) -> Student:
    service = get_service(req.service_id)
    current_students = list_students(service_id=service.id)
    if len(current_students) >= service.capacity:
        raise ValueError("Servis koltuk kapasitesi dolu.")

    with get_connection() as conn:
        cur = conn.cursor()
        max_id = int(
            cur.execute("SELECT COALESCE(MAX(id), 0) FROM students").fetchone()[0]
        )
        next_id = max_id + 1
        code = req.student_code.strip() or f"{1000 + next_id}"
        phone = req.parent_phone.strip() or f"0532 100 10 {next_id:02d}"
        cur.execute(
            """
            INSERT INTO students (
                id, name, stop_name, lat, lng, attending,
                service_id, student_code, parent_name, parent_phone, parent_pin,
                boarded, blood_type, health_tags, health_note, emergency_contact_phone
            )
            VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?)
            """,
            (
                next_id,
                req.name.strip(),
                req.stop_name.strip(),
                req.lat,
                req.lng,
                service.id,
                code,
                req.parent_name.strip() or None,
                phone,
                req.parent_pin.strip() or "1234",
                req.blood_type,
                json.dumps(req.health_tags, ensure_ascii=False),
                req.health_note.strip(),
                req.emergency_contact_phone.strip() or phone,
            ),
        )
        row = cur.execute("SELECT * FROM students WHERE id = ?", (next_id,)).fetchone()
    return _row_to_student(row)


def update_student_details(
    student_id: int, req: StudentUpdateRequest
) -> Optional[Student]:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM students WHERE id = ?", (student_id,)
        ).fetchone()
        if row is None:
            return None

        updates: Dict[str, object] = {}
        if req.name is not None:
            updates["name"] = req.name.strip()
        if req.stop_name is not None:
            updates["stop_name"] = req.stop_name.strip()
        if req.lat is not None:
            updates["lat"] = req.lat
        if req.lng is not None:
            updates["lng"] = req.lng
        if req.attending is not None:
            updates["attending"] = 1 if req.attending else 0
            if not req.attending:
                updates["boarded"] = 0
                updates["boarded_time"] = None
        if req.boarded is not None:
            updates["boarded"] = 1 if req.boarded else 0
            updates["boarded_time"] = (
                req.boarded_time or datetime.now().strftime("%H:%M")
                if req.boarded
                else None
            )
        if req.parent_name is not None:
            updates["parent_name"] = req.parent_name.strip()
        if req.parent_phone is not None:
            updates["parent_phone"] = req.parent_phone.strip()
        if req.blood_type is not None:
            updates["blood_type"] = req.blood_type
        if req.health_tags is not None:
            updates["health_tags"] = json.dumps(req.health_tags, ensure_ascii=False)
        if req.health_note is not None:
            updates["health_note"] = req.health_note.strip()
        if req.emergency_contact_phone is not None:
            updates["emergency_contact_phone"] = req.emergency_contact_phone.strip()

        if updates:
            set_clause = ", ".join(f"{col} = ?" for col in updates.keys())
            params = list(updates.values()) + [student_id]
            conn.execute(f"UPDATE students SET {set_clause} WHERE id = ?", params)

        updated_row = conn.execute(
            "SELECT * FROM students WHERE id = ?", (student_id,)
        ).fetchone()
    return _row_to_student(updated_row)


def delete_student(student_id: int) -> bool:
    with get_connection() as conn:
        cur = conn.execute("DELETE FROM students WHERE id = ?", (student_id,))
        return cur.rowcount > 0


def update_student_attendance(student_id: int, attending: bool) -> Optional[Student]:
    return update_student_details(
        student_id, StudentUpdateRequest(attending=attending)
    )


def update_bus_gps_location(
    service_id: int,
    lat: float,
    lng: float,
    accuracy: Optional[float] = None,
    speed_kmh: Optional[float] = None,
    is_trip_active: Optional[bool] = None,
) -> ServiceProfile:
    ts = datetime.now().strftime("%H:%M:%S")
    with get_connection() as conn:
        row = conn.execute(
            "SELECT id, is_trip_active FROM services WHERE id = ?", (service_id,)
        ).fetchone()
        target_id = int(row["id"]) if row is not None else 1
        next_trip = (
            (1 if is_trip_active else 0)
            if is_trip_active is not None
            else (int(row["is_trip_active"]) if row is not None else 0)
        )
        conn.execute(
            """
            UPDATE services
            SET bus_lat = ?, bus_lng = ?, gps_accuracy = ?, gps_speed_kmh = ?,
                gps_updated_at = ?, is_trip_active = ?
            WHERE id = ?
            """,
            (lat, lng, accuracy, speed_kmh, ts, next_trip, target_id),
        )
        updated = conn.execute(
            "SELECT * FROM services WHERE id = ?", (target_id,)
        ).fetchone()
    return _row_to_service(updated)


def update_service_settings(
    service_id: int, req: ServiceSettingsUpdateRequest
) -> ServiceProfile:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM services WHERE id = ?", (service_id,)
        ).fetchone()
        if row is None:
            raise ValueError("Servis bulunamadı.")

        updates: Dict[str, object] = {}
        if req.driver_name is not None:
            updates["driver_name"] = req.driver_name.strip()
        if req.driver_phone is not None:
            updates["driver_phone"] = req.driver_phone.strip()
        if req.school_phone is not None:
            updates["school_phone"] = req.school_phone.strip()
        if req.capacity is not None:
            student_count = conn.execute(
                "SELECT COUNT(*) FROM students WHERE service_id = ?", (service_id,)
            ).fetchone()[0]
            updates["capacity"] = max(req.capacity, int(student_count))
        if req.school is not None:
            updates["school_name"] = req.school.name
            updates["school_address"] = req.school.address
            updates["school_lat"] = req.school.lat
            updates["school_lng"] = req.school.lng
            if service_id == 1:
                conn.execute(
                    "UPDATE school SET name = ?, address = ?, lat = ?, lng = ? WHERE id = 1",
                    (
                        req.school.name,
                        req.school.address,
                        req.school.lat,
                        req.school.lng,
                    ),
                )
        if req.is_trip_active is not None:
            updates["is_trip_active"] = 1 if req.is_trip_active else 0

        if updates:
            set_clause = ", ".join(f"{col} = ?" for col in updates.keys())
            params = list(updates.values()) + [service_id]
            conn.execute(f"UPDATE services SET {set_clause} WHERE id = ?", params)

        updated = conn.execute(
            "SELECT * FROM services WHERE id = ?", (service_id,)
        ).fetchone()
    return _row_to_service(updated)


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


def list_notifications(
    limit: int = 50, service_id: Optional[int] = None
) -> List[NotificationItem]:
    with get_connection() as conn:
        if service_id is None:
            rows = conn.execute(
                """
                SELECT id, timestamp, target, category, message, student_id, service_id
                FROM notifications
                ORDER BY id DESC
                LIMIT ?
                """,
                (limit,),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT id, timestamp, target, category, message, student_id, service_id
                FROM notifications
                WHERE service_id = ?
                ORDER BY id DESC
                LIMIT ?
                """,
                (service_id, limit),
            ).fetchall()
    return [
        NotificationItem(
            id=int(r["id"]),
            timestamp=r["timestamp"],
            target=r["target"],
            category=r["category"],
            message=r["message"],
            student_id=int(r["student_id"]) if r["student_id"] is not None else None,
            service_id=int(r["service_id"] or 1),
        )
        for r in rows
    ]


def add_notification(
    target: str,
    category: str,
    message: str,
    student_id: Optional[int] = None,
    service_id: int = 1,
) -> NotificationItem:
    ts = datetime.now().strftime("%H:%M")
    with get_connection() as conn:
        cur = conn.execute(
            """
            INSERT INTO notifications (timestamp, target, category, message, student_id, service_id)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (ts, target, category, message, student_id, service_id),
        )
        new_id = cur.lastrowid
    return NotificationItem(
        id=int(new_id),
        timestamp=ts,
        target=target,
        category=category,
        message=message,
        student_id=student_id,
        service_id=service_id,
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
