"""Shared pytest config for scripts/integration_tests and
scripts/regression_tests, both of which run against a real, already-deployed
instance (never in-process, unlike application/sample-service/tests/).

Lives here — the common parent of both directories — rather than in
either one individually: gitlab/deploy/deploy-qa.yml invokes both
directories in a single `pytest scripts/integration_tests
scripts/regression_tests --target-url=...` call, and pytest only resolves
a `--target-url` CLI option / a `base_url` fixture from conftest.py files
between the invocation's rootdir and each test file's own directory — a
conftest.py inside one sibling directory is never visible to the other.
"""

import pytest


def pytest_addoption(parser: pytest.Parser) -> None:
    parser.addoption(
        "--target-url",
        action="store",
        required=True,
        help="Base URL of the deployed sample-service instance to test against.",
    )


@pytest.fixture(scope="session")
def base_url(pytestconfig: pytest.Config) -> str:
    return pytestconfig.getoption("--target-url").rstrip("/")
