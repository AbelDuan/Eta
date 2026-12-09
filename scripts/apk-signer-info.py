#!/usr/bin/env python3
"""不依赖 apksigner，直接解析 APK Signing Block 里 v2(0x7109871a)/v3(0xf05368c0) 签名，
打印方案、APK Signing Block 偏移和首张签名证书的 SHA-256（静态审计用）。"""
import hashlib
import struct
import sys

MAGIC = b"APK Sig Block 42"
SCHEMES = {0x7109871A: "v2", 0xF05368C0: "v3", 0x1B93AD61: "v3.1"}


def lp(buf, off):
    """读 uint32 长度前缀的切片，返回 (payload, next_off)。"""
    (n,) = struct.unpack_from("<I", buf, off)
    return buf[off + 4:off + 4 + n], off + 4 + n


def parse_signer_cert(value):
    signers, _ = lp(value, 0)
    signer, _ = lp(signers, 0)
    signed_data, _ = lp(signer, 0)
    digests, off = lp(signed_data, 0)
    certs, _ = lp(signed_data, off)
    der, _ = lp(certs, 0)
    return der


def main(path):
    data = open(path, "rb").read()
    eocd = data.rfind(b"PK\x05\x06")
    if eocd < 0:
        sys.exit("不是 zip/apk")
    (cd_size,) = struct.unpack_from("<I", data, eocd + 12)
    (cd_off,) = struct.unpack_from("<I", data, eocd + 16)
    magic_at = data.rfind(MAGIC)
    if magic_at < 0:
        sys.exit("没有 APK Signing Block（未签名或仅 v1）")
    (block_size,) = struct.unpack_from("<Q", data, magic_at - 8)
    block_start = magic_at + 16 - 8 - block_size
    print(f"file            {path} ({len(data)} bytes)")
    print(f"central dir     offset={cd_off} size={cd_size}")
    print(f"signing block   offset={block_start} size={block_size + 8}")
    off = block_start + 8
    end = magic_at - 8
    while off < end:
        (plen,) = struct.unpack_from("<Q", data, off)
        (sid,) = struct.unpack_from("<I", data, off + 8)
        value = data[off + 12:off + 8 + plen]
        if sid in SCHEMES:
            der = parse_signer_cert(value)
            print(f"{SCHEMES[sid]:<15} id=0x{sid:08x} cert-sha256={hashlib.sha256(der).hexdigest()}")
        else:
            print(f"other           id=0x{sid:08x} len={plen - 4}")
        off += 8 + plen


if __name__ == "__main__":
    for p in sys.argv[1:] or ["base.apk"]:
        main(p)
