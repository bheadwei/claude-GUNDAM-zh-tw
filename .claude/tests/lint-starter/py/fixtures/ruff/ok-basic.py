import logging
import os

log = logging.getLogger(__name__)


def home(bucket: list[str] | None = None) -> str | None:
    try:
        return os.environ["HOME"]
    except KeyError:
        log.warning("HOME 沒有設定 %s", bucket)
        return None
