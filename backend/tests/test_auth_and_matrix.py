import httpx
import pytest

from app import database, main
from app.kds_engine import order_stops_optimal
from app.models import Coordinate, School, Student
from app.routing_service import RouteProvider, RouteResult


class AsymmetricMatrixProvider(RouteProvider):
    """Tek yonlu bulvar nedeniyle 1->2 yonu hizli (2 dk), 2->1 yonu yavas (18 dk) olan matris."""

    async def get_route(self, waypoints):
        return RouteResult(
            distance_km=5.0,
            duration_min=10.0,
            polyline=[[lat, lng] for lat, lng in waypoints],
            provider="matrix_test",
        )

    async def get_duration_matrix(self, points):
        # 0=Servis, 1=OgrenciA, 2=OgrenciB, 3=Okul
        # Kus ucusu olarak Servis -> B daha yakin gorunse bile (3 dk vs 4 dk),
        # B -> A tek yonlu U-donusu yuzunden 18 dk suruyor (3 + 18 + 4 = 25 dk),
        # oysa Servis -> A -> B -> Okul (4 + 2 + 3 = 9 dk) cok daha hizli!
        return [
            [0.0, 4.0, 3.0, 12.0],
            [4.0, 0.0, 2.0, 8.0],
            [15.0, 18.0, 0.0, 3.0],
            [12.0, 8.0, 4.0, 0.0],
        ]


@pytest.mark.asyncio
async def test_asymmetric_duration_matrix_picks_faster_street_direction():
    start = Coordinate(lat=37.070, lng=37.330)
    # B duragi kus ucusu servise daha yakin, ama matris A -> B sirasini secmeli
    student_a = Student(id=10, name="A", stop_name="Durak A", lat=37.078, lng=37.340)
    student_b = Student(id=20, name="B", stop_name="Durak B", lat=37.071, lng=37.332)
    school = School(name="Okul", address="Gaziantep", lat=37.088, lng=37.350)

    ordered = await order_stops_optimal(
        start,
        [student_a, student_b],
        school,
        [],
        AsymmetricMatrixProvider(),
    )
    assert [s.id for s in ordered] == [10, 20]


@pytest.mark.asyncio
async def test_driver_register_invite_parent_assign_and_live_gps(tmp_path, monkeypatch):
    test_db = tmp_path / "test_decisionflow.db"
    monkeypatch.setattr(database, "DB_PATH", test_db)
    database.init_db()

    transport = httpx.ASGITransport(app=main.app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        # 1. Yeni sofor ve servis kaydi -> davet kodu uretilmeli
        reg_driver = await client.post(
            "/api/auth/driver/register",
            json={
                "driver_name": "Ali Demir",
                "plate": "27 S 8899",
                "driver_phone": "0535 888 99 00",
                "pin": "4321",
                "capacity": 14,
                "school": {
                    "name": "Gaziantep Fen Lisesi",
                    "address": "Sahinbey",
                    "lat": 37.0182,
                    "lng": 37.3887,
                },
            },
        )
        assert reg_driver.status_code == 200, reg_driver.text
        drv_body = reg_driver.json()
        invite_code = drv_body["service"]["invite_code"]
        service_id = drv_body["service"]["id"]
        assert invite_code.startswith("GS-")

        # 2. Veli davet kodunu sorgular ve ev duragi ile kayit olur -> servise atanir
        chk = await client.get(f"/api/auth/invite/{invite_code}")
        assert chk.status_code == 200
        assert chk.json()["plate"] == "27 S 8899"

        reg_parent = await client.post(
            "/api/auth/parent/register",
            json={
                "invite_code": invite_code,
                "student_name": "Zeynep Demir",
                "parent_name": "Fatma Demir",
                "parent_phone": "0544 333 22 11",
                "pin": "5566",
                "stop_name": "Binevler Meydani",
                "lat": 37.0472,
                "lng": 37.3395,
                "blood_type": "0 Rh-",
                "health_tags": ["Alerji"],
                "health_note": "Ari sokmasi alerjisi",
            },
        )
        assert reg_parent.status_code == 200, reg_parent.text
        student_id = reg_parent.json()["student"]["id"]
        assert reg_parent.json()["student"]["service_id"] == service_id

        # 3. Veli telefon numarasi ve sifresiyle giris yapar
        login_parent = await client.post(
            "/api/auth/parent/login",
            json={"phone_or_code": "05443332211", "pin": "5566"},
        )
        assert login_parent.status_code == 200
        assert login_parent.json()["student"]["name"] == "Zeynep Demir"

        # 4. Sofor telefonundan gercek canli GPS konumu gonderir
        gps_res = await client.post(
            "/api/service/location",
            json={
                "service_id": service_id,
                "lat": 37.0514,
                "lng": 37.3419,
                "accuracy": 4.8,
                "speed_kmh": 34.5,
                "is_trip_active": True,
            },
        )
        assert gps_res.status_code == 200

        # 5. Veli canli takip uc noktasindan servisin gercek konumunu ve aktiflik bilgisini alir
        live_res = await client.get(f"/api/service/live?service_id={service_id}")
        assert live_res.status_code == 200
        live_body = live_res.json()
        assert live_body["service"]["bus_location"]["lat"] == pytest.approx(37.0514)
        assert live_body["service"]["gps_accuracy"] == pytest.approx(4.8)
        assert live_body["service"]["is_trip_active"] is True
        assert any(s["id"] == student_id for s in live_body["students"])
