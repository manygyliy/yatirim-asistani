import pytest

from asistan.config import load_config
from asistan.sources import http


@pytest.fixture
def cfg():
    return load_config()


@pytest.fixture(autouse=True)
def no_network(request, monkeypatch):
    """Canlı olarak işaretlenmeyen testler internete çıkamaz."""
    if request.node.get_closest_marker("live"):
        return

    class NetworkBlocked(BaseException):  # Exception değil: kod içinde yakalanıp gizlenemesin
        pass

    def blocked(req, *a, **k):
        raise NetworkBlocked(f"Test ağa çıkmaya çalıştı: {getattr(req, 'full_url', req)}")

    monkeypatch.setattr(http.urllib.request, "urlopen", blocked)
