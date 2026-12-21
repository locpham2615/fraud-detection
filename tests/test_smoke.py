import re

import fraudsms


def test_package_exposes_semver_version() -> None:
    assert re.fullmatch(r"\d+\.\d+\.\d+", fraudsms.__version__)
