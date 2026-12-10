import sys
from pathlib import Path

import httpx
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import main
from app.kds_engine import BOARDING_DWELL_MIN, compute_stop_etas
from app.models import Student
from app.routing_service import RouteProvider, RouteResult


def _student(student_id, lat, lng):
    return Student(
        id=student_id,
        name=f"Ogrenci {student_id}",
        stop_name=f"Durak {student_id}",
        lat=lat,
        lng=lng,
    )


def test_stop_eta_accumulates_legs():
    waypoints = [(37.00, 37.00), (37.01, 37.01), (37.02, 37.02)]
    eta, dist = compute_stop_etas(
        waypoints, [5.0, 7.0], [2.0, 3.0], [_student(1, 37.01, 37.01)]
    )
    assert eta == {1: 5.0}
    assert dist == {1: 2.0}


def test_stop_eta_adds_boarding_dwell_for_previous_stops():
    waypoints = [(37.00, 37.00), (37.01, 37.01), (37.02, 37.02), (37.03, 37.03)]
    students = [_student(1, 37.01, 37.01), _student(2, 37.02, 37.02)]
    eta, _ = compute_stop_etas(waypoints, [5.0, 3.0, 4.0], [1.0, 1.0, 1.0], students)
    assert eta[1] == 5.0
    assert eta[2] == round(8.0 + BOARDING_DWELL_MIN, 1)


def test_stop_eta_ignores_detour_points():
    # Ortadaki nokta bir sapma noktasi, hicbir ogrenciye ait degil.
    waypoints = [(37.00, 37.00), (37.005, 37.005), (37.01, 37.01), (37.02, 37.02)]
    eta, dist = compute_stop_etas(
        waypoints, [2.0, 3.0, 4.0], [1.0, 1.0, 1.0], [_student(1, 37.01, 37.01)]
    )
    assert eta == {1: 5.0}
    assert dist == {1: 2.0}


def test_stop_eta_applies_duration_scale():
    waypoints = [(37.00, 37.00), (37.01, 37.01), (37.02, 37.02)]
    eta, _ = compute_stop_etas(
        waypoints, [10.0, 5.0], [1.0, 1.0], [_student(1, 37.01, 37.01)], duration_scale=1.5
    )
    assert eta == {1: 15.0}


def test_stop_eta_returns_empty_when_leg_count_mismatches():
    waypoints = [(37.00, 37.00), (37.01, 37.01), (37.02, 37.02)]
    assert compute_stop_etas(waypoints, [5.0], [1.0], [_student(1, 37.01, 37.01)]) == ({}, {})


def test_two_students_on_same_coordinate_are_both_matched():
    waypoints = [(37.00, 37.00), (37.01, 37.01), (37.01, 37.01), (37.02, 37.02)]
    students = [_student(1, 37.01, 37.01), _student(2, 37.01, 37.01)]
    eta, _ = compute_stop_etas(waypoints, [4.0, 0.0, 3.0], [1.0, 0.0, 1.0], students)
    assert set(eta) == {1, 2}


class _FakeProvider(RouteProvider):
    """Her ara nokta arasi 2 dakika ve 1 km donduren sahte rota saglayici."""

    async def get_route(self, waypoints):
        legs = len(waypoints) - 1
        return RouteResult(
            distance_km=float(legs),
            duration_min=float(legs * 2),
            polyline=[[lat, lng] for lat, lng in waypoints],
            provider="fake",
            leg_durations_min=[2.0] * legs,
            leg_distances_km=[1.0] * legs,
        )


@pytest.mark.asyncio
async def test_optimize_uses_students_and_school_sent_by_client(monkeypatch):
    monkeypatch.setattr(main, "route_provider", _FakeProvider())
    payload = {
        "bus_location": {"lat": 37.0, "lng": 37.0},
        "attending_student_ids": [901, 902],
        "students": [
            {"id": 901, "name": "A", "stop_name": "Durak A", "lat": 37.01, "lng": 37.01},
            {"id": 902, "name": "B", "stop_name": "Durak B", "lat": 37.02, "lng": 37.02},
            {"id": 903, "name": "C", "stop_name": "Durak C", "lat": 37.03, "lng": 37.03},
        ],
        "school": {"name": "Deneme Okulu", "address": "Gaziantep", "lat": 37.05, "lng": 37.05},
    }
    transport = httpx.ASGITransport(app=main.app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        response = await client.post("/api/route/optimize", json=payload)

    assert response.status_code == 200, response.text
    body = response.json()
    assert sorted(body["ordered_stop_ids"]) == [901, 902]
    assert body["skipped_student_ids"] == [903]
    # Rota son noktasi istemcinin gonderdigi okul olmali, veritabanindaki okul degil.
    assert body["polyline"][-1] == [37.05, 37.05]
    assert set(body["stop_eta_minutes"]) == {"901", "902"}
    assert body["stop_eta_minutes"][str(body["ordered_stop_ids"][0])] == 2.0


@pytest.mark.asyncio
async def test_optimize_still_works_without_client_data(monkeypatch):
    monkeypatch.setattr(main, "route_provider", _FakeProvider())
    payload = {
        "bus_location": {"lat": 37.0812, "lng": 37.3185},
        "attending_student_ids": [1, 2, 3],
    }
    transport = httpx.ASGITransport(app=main.app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
        response = await client.post("/api/route/optimize", json=payload)

    assert response.status_code == 200, response.text
    assert sorted(response.json()["ordered_stop_ids"]) == [1, 2, 3]
