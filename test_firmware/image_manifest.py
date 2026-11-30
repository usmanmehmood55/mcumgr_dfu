#!/usr/bin/env python3
"""Print the HIL manifest for a signed fixture image."""
import argparse
import hashlib
import json
import struct
from pathlib import Path


def manifest(board, path):
    image = path.read_bytes()
    magic, _, header, protected, size, _, major, minor, patch, build = (
        struct.unpack_from("<IIHHIIBBHI", image)
    )
    if magic != 0x96F3B83D:
        raise ValueError(f"{path} is not an MCUboot image")
    signed_end = header + size + protected
    tlv_magic, tlv_size = struct.unpack_from("<HH", image, signed_end)
    if tlv_magic != 0x6907 or signed_end + tlv_size > len(image):
        raise ValueError(f"{path} has an invalid MCUboot TLV section")
    offset = signed_end + 4
    while offset < signed_end + tlv_size:
        tag, length = struct.unpack_from("<HH", image, offset)
        offset += 4
        hash_image = {0x10: hashlib.sha256, 0x11: hashlib.sha384, 0x12: hashlib.sha512}.get(tag)
        if hash_image is not None:
            digest = hash_image(image[:signed_end]).digest()
            if image[offset:offset + length] != digest:
                raise ValueError(f"{path} has a mismatched MCUboot hash")
            return {
                "build_passed": True,
                "side": board,
                "image": {
                    "path": str(path.resolve()),
                    "file_sha256": hashlib.sha256(image).hexdigest(),
                    "image_hash": digest.hex(),
                    "version": [major, minor, patch, build],
                },
            }
        offset += length
    raise ValueError(f"{path} has no MCUboot image hash TLV")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("board", choices=["nrf52832", "nrf52840", "nrf54l15"])
    parser.add_argument("image", type=Path)
    args = parser.parse_args()
    print(json.dumps(manifest(args.board, args.image), indent=2))
