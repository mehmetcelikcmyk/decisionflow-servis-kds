
import pytest
from pydantic import ValidationError

from app.models import WhatIfRequest


def valid_data():
    return {
        "bus_location": {"lat": 37.08, "lng": 37.31},
        "attending_student_ids": [1, 2, 3],
        "traffic_multiplier": 1.0,
        "blocked_points": [],
    }


def test_valid_what_if_request():
    request = WhatIfRequest(**valid_data())
    assert request.attending_student_ids == [1, 2, 3]


def test_empty_student_list_rejected():
    data = valid_data()
    data["attending_student_ids"] = []

    with pytest.raises(ValidationError):
        WhatIfRequest(**data)


def test_duplicate_student_ids_rejected():
    data = valid_data()
    data["attending_student_ids"] = [1, 2, 2]

    with pytest.raises(ValidationError):
        WhatIfRequest(**data)


def test_non_positive_student_id_rejected():
    data = valid_data()
    data["attending_student_ids"] = [1, 0]

    with pytest.raises(ValidationError):
        WhatIfRequest(**data)


@pytest.mark.parametrize("multiplier", [0.4, 3.1, 0])
def test_invalid_traffic_multiplier_rejected(multiplier):
    data = valid_data()
    data["traffic_multiplier"] = multiplier

    with pytest.raises(ValidationError):
        WhatIfRequest(**data)
