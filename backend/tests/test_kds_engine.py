import pytest
from app.routing_service import haversine_km
from types import SimpleNamespace

from app.kds_engine import (
    _get_case_match_score,
    _validate_weights,
    DEFAULT_CASE_WEIGHTS,
    rank_hospitals_topsis,
    order_stops_nearest_neighbor,
)

from app.models import (
    Hospital,
    EmergencyWeights,
    Coordinate,
    Student,
    School,
)
@pytest.fixture
def sample_hospital():
    return Hospital(
        id=1,
        name="Test Hastanesi",
        district="Şahinbey",
        lat=37.0,
        lng=37.0,
        pediatric_er_score=8.0,
        trauma_score=8.0,
        allergy_score=10.0,
        fever_score=8.0,
        occupancy_percent=30.0,
    )


class FakeRouteProvider:
    """İnternet kullanmadan test rotası üretir."""

    async def get_route(self, coordinates):
        return SimpleNamespace(
            distance_km=5.0,
            duration_min=10.0,
            polyline=[
                [37.0, 37.0],
                [37.1, 37.1],
            ],
        )

class FailingRouteProvider:
    """Yanlışlıkla rota istenirse testi başarısız yapar."""

    async def get_route(self, coordinates):
        raise AssertionError("Boş hastane listesinde rota istenmemeli!")

@pytest.mark.asyncio
async def test_empty_hospital_list():
    result = await rank_hospitals_topsis(
        bus_location=Coordinate(lat=37.0, lng=37.0),
        hospitals=[],
        emergency_type="bayilma",
        weights=DEFAULT_CASE_WEIGHTS["bayilma"],
        route_provider=FailingRouteProvider(),
    )

    assert result == []


@pytest.mark.asyncio
async def test_single_hospital_score_is_half(sample_hospital):
    result = await rank_hospitals_topsis(
        bus_location=Coordinate(lat=37.0, lng=37.0),
        hospitals=[sample_hospital],
        emergency_type="alerji",
        weights=DEFAULT_CASE_WEIGHTS["alerji"],
        route_provider=FakeRouteProvider(),
    )

    assert len(result) == 1
    assert result[0].topsis_score == 0.5
    assert result[0].case_match_score == 10


@pytest.mark.asyncio
async def test_topsis_scores_are_between_zero_and_one(sample_hospital):
    result = await rank_hospitals_topsis(
        bus_location=Coordinate(lat=37.0, lng=37.0),
        hospitals=[sample_hospital],
        emergency_type="travma",
        weights=DEFAULT_CASE_WEIGHTS["travma"],
        route_provider=FakeRouteProvider(),
    )

    for hospital in result:
        assert 0 <= hospital.topsis_score <= 1


@pytest.mark.asyncio
async def test_unknown_emergency_type_in_ranking(sample_hospital):
    with pytest.raises(ValueError):
        await rank_hospitals_topsis(
            bus_location=Coordinate(lat=37.0, lng=37.0),
            hospitals=[sample_hospital],
            emergency_type="bilinmeyen",
            weights=DEFAULT_CASE_WEIGHTS["bayilma"],
            route_provider=FakeRouteProvider(),
        )


class WeightTestRouteProvider:
    async def get_route(self, coordinates):
        hospital_lat = coordinates[1][0]

        if hospital_lat == 37.01:
            duration = 5.0
            distance = 3.0
        else:
            duration = 20.0
            distance = 15.0

        return SimpleNamespace(
            distance_km=distance,
            duration_min=duration,
            polyline=[],
        )


@pytest.mark.asyncio
async def test_weights_change_hospital_ranking():

    fast_hospital = Hospital(
        id=1,
        name="Hızlı Hastane",
        district="Şahinbey",
        lat=37.01,
        lng=37.0,
        pediatric_er_score=2,
        trauma_score=2,
        allergy_score=2,
        fever_score=2,
        occupancy_percent=20,
    )

    specialist_hospital = Hospital(
        id=2,
        name="Uzman Hastane",
        district="Şahinbey",
        lat=37.02,
        lng=37.0,
        pediatric_er_score=10,
        trauma_score=10,
        allergy_score=10,
        fever_score=10,
        occupancy_percent=80,
    )

    hospitals = [fast_hospital, specialist_hospital]

    # İlk senaryo: Varış süresi en önemli kriter.
    speed_weights = EmergencyWeights(
        duration=0.90,
        occupancy=0.05,
        pediatric_er=0.025,
        case_match=0.025,
    )

    # İkinci senaryo: Uzmanlık ve vaka uyumu önemli.
    specialist_weights = EmergencyWeights(
        duration=0.025,
        occupancy=0.025,
        pediatric_er=0.45,
        case_match=0.50,
    )

    provider = WeightTestRouteProvider()
    location = Coordinate(lat=37.0, lng=37.0)

    speed_result = await rank_hospitals_topsis(
        bus_location=location,
        hospitals=hospitals,
        emergency_type="alerji",
        weights=speed_weights,
        route_provider=provider,
    )

    specialist_result = await rank_hospitals_topsis(
        bus_location=location,
        hospitals=hospitals,
        emergency_type="alerji",
        weights=specialist_weights,
        route_provider=provider,
    )
    assert speed_result[0].topsis_score == pytest.approx(0.9594, abs=0.001)
    assert specialist_result[0].topsis_score == pytest.approx(0.9535, abs=0.001)

    # Hız önceliğinde hızlı hastane birinci olmalı.
    assert speed_result[0].hospital_id == 1

    # Uzmanlık önceliğinde uzman hastane birinci olmalı.
    assert specialist_result[0].hospital_id == 2
@pytest.mark.asyncio
async def test_hospital_reason_contains_case_match(sample_hospital):
    result = await rank_hospitals_topsis(
        bus_location=Coordinate(lat=37.0, lng=37.0),
        hospitals=[sample_hospital],
        emergency_type="alerji",
        weights=DEFAULT_CASE_WEIGHTS["alerji"],
        route_provider=FakeRouteProvider(),
    )

    assert len(result) == 1
    assert "vaka uyumu 10.0/10" in result[0].reason
    assert "acil servis doluluğu %30" in result[0].reason

def test_route_contains_all_students_once():
    start = Coordinate(lat=37.00, lng=37.00)

    students = [
        Student(
            id=1, name="Ali", stop_name="Durak 1",
            lat=37.01, lng=37.01
        ),
        Student(
            id=2, name="Ayşe", stop_name="Durak 2",
            lat=37.02, lng=37.03
        ),
        Student(
            id=3, name="Mehmet", stop_name="Durak 3",
            lat=37.04, lng=37.02
        ),
        Student(
            id=4, name="Zeynep", stop_name="Durak 4",
            lat=37.03, lng=37.05
        ),
    ]

    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.06,
        lng=37.06,
    )

    result = order_stops_nearest_neighbor(
        start, students, school, []
    )

    result_ids = [student.id for student in result]

    assert len(result) == 4
    assert len(set(result_ids)) == 4
    assert set(result_ids) == {1, 2, 3, 4}

def test_route_with_one_student():
    start = Coordinate(lat=37.00, lng=37.00)

    student = Student(
        id=1,
        name="Ali",
        stop_name="Durak 1",
        lat=37.01,
        lng=37.01,
    )

    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.05,
        lng=37.05,
    )

    result = order_stops_nearest_neighbor(
        start, [student], school, []
    )

    assert len(result) == 1
    assert result[0].id == 1


def test_route_with_no_students():
    start = Coordinate(lat=37.00, lng=37.00)

    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.05,
        lng=37.05,
    )

    result = order_stops_nearest_neighbor(
        start, [], school, []
    )

    assert result == []

def test_two_opt_does_not_increase_route_cost():
    start = Coordinate(lat=37.00, lng=37.00)

    students = [
        Student(id=1, name="Ali", stop_name="Durak 1",
                lat=37.01, lng=37.01),
        Student(id=2, name="Ayşe", stop_name="Durak 2",
                lat=37.02, lng=37.03),
        Student(id=3, name="Mehmet", stop_name="Durak 3",
                lat=37.04, lng=37.02),
        Student(id=4, name="Zeynep", stop_name="Durak 4",
                lat=37.03, lng=37.05),
    ]

    school = School(
        name="Test Okulu",
        address="Gaziantep",
        lat=37.06,
        lng=37.06,
    )

    # Nearest Neighbor başlangıç rotasını oluştur.
    remaining = list(students)
    baseline = []
    current_lat = start.lat
    current_lng = start.lng

    while remaining:
        next_student = min(
            remaining,
            key=lambda student: haversine_km(
                current_lat,
                current_lng,
                student.lat,
                student.lng,
            ),
        )

        baseline.append(next_student)
        remaining.remove(next_student)
        current_lat = next_student.lat
        current_lng = next_student.lng

    # Toplam rota mesafesini hesapla.
    def route_distance(route):
        total = haversine_km(
            start.lat, start.lng,
            route[0].lat, route[0].lng
        )

        for i in range(len(route) - 1):
            total += haversine_km(
                route[i].lat,
                route[i].lng,
                route[i + 1].lat,
                route[i + 1].lng,
            )

        total += haversine_km(
            route[-1].lat, route[-1].lng,
            school.lat, school.lng,
        )

        return total

    baseline_distance = route_distance(baseline)

    optimized = order_stops_nearest_neighbor(
        start, students, school, []
    )

    optimized_distance = route_distance(optimized)

    assert optimized_distance <= baseline_distance + 1e-9

def test_weights_sum_to_one():
    weights = _validate_weights(DEFAULT_CASE_WEIGHTS["bayilma"])

    assert sum(weights) == pytest.approx(1.0)


def test_zero_weights_raise_error():
    weights = EmergencyWeights(
        duration=0,
        occupancy=0,
        pediatric_er=0,
        case_match=0,
    )

    with pytest.raises(ValueError):
        _validate_weights(weights)


def test_allergy_case_match(sample_hospital):
    score = _get_case_match_score(sample_hospital, "alerji")

    assert score == 10


def test_trauma_case_match(sample_hospital):
    score = _get_case_match_score(sample_hospital, "travma")

    assert score == 8


def test_unknown_emergency_type(sample_hospital):
    with pytest.raises(ValueError):
        _get_case_match_score(sample_hospital, "bilinmeyen")

@pytest.mark.asyncio
async def test_identical_hospitals_have_equal_topsis_scores(sample_hospital):
    second_hospital = sample_hospital.model_copy(
        update={
            "id": 2,
            "name": "İkinci Test Hastanesi",
        }
    )

    result = await rank_hospitals_topsis(
        bus_location=Coordinate(lat=37.0, lng=37.0),
        hospitals=[sample_hospital, second_hospital],
        emergency_type="alerji",
        weights=DEFAULT_CASE_WEIGHTS["alerji"],
        route_provider=FakeRouteProvider(),
    )

    assert len(result) == 2
    assert result[0].topsis_score == pytest.approx(0.5)
    assert result[1].topsis_score == pytest.approx(0.5)