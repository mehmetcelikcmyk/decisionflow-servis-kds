import asyncio
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import httpx
from app.main import app


async def run_tests():
    transport = httpx.ASGITransport(app=app)
    async with httpx.AsyncClient(transport=transport, base_url="http://testserver") as client:
        # 1. Health
        r = await client.get("/api/health")
        assert r.status_code == 200, r.text
        print("1. HEALTH:", r.json())

        # 2. Students
        r = await client.get("/api/students")
        assert r.status_code == 200 and len(r.json()["students"]) == 12
        print("2. STUDENTS OK, count:", len(r.json()["students"]))

        # 3. Hospitals
        r = await client.get("/api/hospitals")
        assert r.status_code == 200 and len(r.json()["hospitals"]) == 5
        print("3. HOSPITALS OK, count:", len(r.json()["hospitals"]))

        # 4. Attendance PATCH (SQLite kalici guncelleme)
        r = await client.patch("/api/students/4/attendance", json={"attending": False})
        assert r.status_code == 200 and r.json()["attending"] is False
        print("4. ATTENDANCE PATCH OK:", r.json()["name"], "attending=", r.json()["attending"])
        # Geri true yapalim ki temiz kalsin
        await client.patch("/api/students/4/attendance", json={"attending": True})

        # 5. Route Optimize + Durak Atlama (OSRM canli test)
        r = await client.post(
            "/api/route/optimize",
            json={
                "bus_location": {"lat": 37.0812, "lng": 37.3185},
                "attending_student_ids": [1, 2, 3, 5, 6, 8, 9, 10, 11, 12],
                "blocked_points": [],
            },
        )
        assert r.status_code == 200, r.text
        opt = r.json()

        # Dinamik durak atlama kontrolleri
        assert set(opt["skipped_student_ids"]) == {4, 7}

        assert set(opt["ordered_stop_ids"]) == {
            1, 2, 3, 5, 6, 8, 9, 10, 11, 12
        }

        assert len(opt["ordered_stop_ids"]) == 10
        assert len(set(opt["ordered_stop_ids"])) == 10

        assert opt["saved_duration_min"] >= 0
        assert opt["saved_fuel_liters"] >= 0

        assert "2 gelmeyen öğrenci" in opt["summary_text"]

        print(
            "5. OPTIMIZE OK:",
            "provider=", opt["provider"],
            "dist_km=", opt["total_distance_km"],
            "dur_min=", opt["total_duration_min"],
            "saved_min=", opt["saved_duration_min"],
            "polyline_pts=", len(opt["polyline"]),
        )

        # 6. Emergency Hospital TOPSIS
        r = await client.post(
            "/api/emergency/hospital",
            json={
                "bus_location": {"lat": 37.0728, "lng": 37.3435},
                "emergency_type": "bayilma",
            },
        )
        assert r.status_code == 200, r.text
        em = r.json()
        top = em["rankings"][0]
        print(
            "6. EMERGENCY TOPSIS OK:",
            "top=", top["name"],
            "score=", top["topsis_score"],
            "eta_min=", top["eta_min"],
        )

        # 7. What-If Scenario
        r = await client.post(
            "/api/route/what-if",
            json={
                "bus_location": {"lat": 37.0812, "lng": 37.3185},
                "attending_student_ids": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
                "traffic_multiplier": 1.35,
                "blocked_points": [
                    {
                        "lat": 37.0695,
                        "lng": 37.3586,
                        "reason": "Ana cadde kapali",
                    }
                ],
            },
        )
        assert r.status_code == 200, r.text
        wi = r.json()
        print("7. WHAT-IF OK: delta=", wi["delta"])

        # 8. Notifications & Emergency Logs
        r_not = await client.get("/api/notifications")
        r_log = await client.get("/api/emergency/logs")
        assert r_not.status_code == 200 and len(r_not.json()) >= 2
        assert r_log.status_code == 200 and len(r_log.json()["logs"]) >= 1
        print("8. SQLITE LOGS OK: notifications=", len(r_not.json()), "emergency_logs=", len(r_log.json()["logs"]))
        print("ALL_TESTS_PASSED")


if __name__ == "__main__":
    asyncio.run(run_tests())
