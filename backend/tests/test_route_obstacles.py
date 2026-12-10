import pytest

from app import main as main_module
from app.models import (
    Coordinate,
    OptimizeRouteRequest,
    School,
    Student,
)
from app.routing_service import RouteResult


class FakeRouteProvider:
    def __init__(self):
        self.waypoints = []

    async def get_route(self, waypoints):
        self.waypoints.append(waypoints)

        return RouteResult(
            distance_km=10.0,
            duration_min=20.0,
            polyline=[[37.07, 37.30], [37.10, 37.35]],
            provider="test",
        )


@pytest.mark.asyncio
async def test_heavy_traffic_increases_normal_route_duration(monkeypatch):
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
    monkeypatch.setattr(main_module, "route_provider", fake_provider)

    request = OptimizeRouteRequest(
        bus_location=Coordinate(lat=37.07, lng=37.30),
        attending_student_ids=[1],
        blocked_points=[
            {
                "lat": 37.09,
                "lng": 37.34,
                "reason": "Yoğun trafik",
                "type": "heavy_traffic",
            }
        ],
    )

    result = await main_module.optimize_route(request)

    assert result.total_distance_km == 10.0
    assert result.total_duration_min == 22.5
    assert len(fake_provider.waypoints[0]) == 3


@pytest.mark.asyncio
async def test_closed_road_adds_detour_waypoints(monkeypatch):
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
    monkeypatch.setattr(main_module, "route_provider", fake_provider)

    request = OptimizeRouteRequest(
        bus_location=Coordinate(lat=37.07, lng=37.30),
        attending_student_ids=[1],
        blocked_points=[
            {
                "lat": 37.09,
                "lng": 37.34,
                "reason": "Yol kapalı",
                "type": "road_closed",
            }
        ],
    )

    result = await main_module.optimize_route(request)

    assert result.total_distance_km == 10.0
    assert len(fake_provider.waypoints[0]) > 3