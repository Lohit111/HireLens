"""Expose the hyphenated auto-fill-agent directory as a Python package."""

from pathlib import Path

__path__ = [str(Path(__file__).with_name("auto-fill-agent"))]
