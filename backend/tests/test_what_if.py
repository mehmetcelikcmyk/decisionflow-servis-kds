
import pytest
from types import SimpleNamespace

from app import main as main_module
from app.models import (
    Coordinate,
    School,
    Student,
    WhatIfRequest,
)
from app.routing_service import RouteResult


class FakeRouteProvider:
    def __init__(self):
        self.results = [
            RouteResult(
                distance_km=10.0,
                duration_min=20.0,
                polyline=[[37.08, 37.31], [37.09, 37.32]],
                provider="test",
            ),
            RouteResult(
                distance_km=12.0,
                duration_min=24.0,
                polyline=[[37.08, 37.31], [37.10, 37.33]],
                provider="test",
            ),
        ]
        self.call_count = 0
        self.waypoints = []

    async def get_route(self, waypoints):
        self.waypoints.append(waypoints)
        result = self.results[self.call_count]
        self.call_count += 1
        return result


@pytest.mark.asyncio
async def test_what_if_calculations(monkeypatch):
    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.10,
        lng=37.35,
    )

    students = [
        Student(
            id=1,
            name="Ali",
            stop_name="Durak 1",
            lat=37.08,
            lng=37.32,
        )
    ]

    monkeypatch.setattr(
        main_module.database,
        "get_school",
        lambda: school,
    )

    monkeypatch.setattr(
        main_module.database,
        "list_students",
        lambda: students,
    )

    fake_provider = FakeRouteProvider()
    monkeypatch.setattr(
        main_module,
        "route_provider",
        fake_provider,
    )

    request = WhatIfRequest(
        bus_location=Coordinate(lat=37.07, lng=37.30),
        attending_student_ids=[1],
        traffic_multiplier=1.5,
        blocked_points=[
            {
                "lat": 37.09,
                "lng": 37.34,
                "reason": "Yol kapalı",
                "type": "road_closed",
            }
        ],
    )

    result = await main_module.run_what_if_scenario(request)

    # Mevcut rota
    assert result.baseline.distance_km == 10.0
    assert result.baseline.duration_min == 20.0
    assert result.baseline.estimated_fuel_liters == 1.2

    # Kapalı yol için sabit mesafe cezası eklenmemeli.
    assert result.scenario.distance_km == 12.0

    # Kapalı yol, yoğun trafik süresi eklememeli.
    assert result.scenario.duration_min == 36.0

    # Yakıt hesabı gerçek senaryo mesafesine göre yapılmalı.
    assert result.scenario.estimated_fuel_liters == 1.44

    # Farklar
    assert result.delta.distance_diff_km == 2.0
    assert result.delta.duration_diff_min == 16.0
    assert result.delta.fuel_diff_liters == 0.24

    # Gecikme 5 dakikadan fazla olduğunda alternatif önerilmeli.
    assert "alternatif" in result.recommendation.lower()

    # İki rota isteği yapılmış olmalı.
    assert fake_provider.call_count == 2

    # Kapalı yol nedeniyle senaryo rotasına ara sapma noktaları eklenmeli.
    assert len(fake_provider.waypoints[1]) > len(fake_provider.waypoints[0])
@pytest.mark.asyncio
async def test_heavy_traffic_adds_delay_without_detour(monkeypatch):
    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.10,
        lng=37.35,
    )

    students = [
        Student(
            id=1,
            name="Ali",
            stop_name="Durak 1",
            lat=37.08,
            lng=37.32,
        )
    ]

    monkeypatch.setattr(main_module.database, "get_school", lambda: school)
    monkeypatch.setattr(main_module.database, "list_students", lambda: students)

    fake_provider = FakeRouteProvider()
    monkeypatch.setattr(main_module, "route_provider", fake_provider)

    request = WhatIfRequest(
        bus_location=Coordinate(lat=37.07, lng=37.30),
        attending_student_ids=[1],
        traffic_multiplier=1.5,
        blocked_points=[
            {
                "lat": 37.09,
                "lng": 37.34,
                "reason": "Yoğun trafik",
                "type": "heavy_traffic",
            }
        ],
    )

    result = await main_module.run_what_if_scenario(request)

    assert result.baseline.duration_min == 20.0
    assert result.scenario.duration_min == 39.8
    assert result.scenario.distance_km == 12.0
    assert len(fake_provider.waypoints[1]) == len(fake_provider.waypoints[0])
    assert fake_provider.call_count == 2