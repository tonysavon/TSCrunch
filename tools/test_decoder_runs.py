"""Check run lengths and long literals in both 6502 decoder modes."""
import pathlib
import tempfile
import unittest

import benchmark_cycles as bench


class AssembledDecoders(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp_context = tempfile.TemporaryDirectory(prefix="tscrunch-benchmark-test-")
        cls.temp = pathlib.Path(cls.temp_context.name)
        cls.standard, cls.inplace = {}, {}
        for name, filename in bench.DECODERS.items():
            path = bench.ROOT / filename
            cls.standard[name] = bench.assemble_decoder(bench.KICKASS, cls.temp, path)
            inplace = cls.temp / ("inplace_" + filename)
            inplace.write_text("#define INPLACE\n" + path.read_text())
            cls.inplace[name] = bench.assemble_decoder(bench.KICKASS, cls.temp, inplace)

    @classmethod
    def tearDownClass(cls):
        cls.temp_context.cleanup()

    def check_runs(self, stream, expected):
        for payload, symbols in self.standard.values():
            bench.count_cycles(payload, stream, expected, 0x0401, symbols)
        # End the packed stream exactly at the last output byte. The
        # terminator is replaced with the saved byte from the header.
        dest = 0xFFF0 - len(expected) - 1
        packed = dest.to_bytes(2, "little") + b"\xa5" + stream
        for name, (payload, symbols) in self.inplace.items():
            with self.subTest(decoder=name, inplace=True):
                bench.count_cycles(payload, packed, expected + b"\xa5", dest, symbols)

    def test_long_literals_and_zero_pages(self):
        block = bytes(range(128))
        self.check_runs((b"\x80" + block) * 2 + b"\x81\x81\x20",
                        block * 2 + bytes(512))

    def test_all_plain_run_lengths(self):
        lengths = range(2, 65)
        stream = b"".join(bytes([0x81 | ((n-1) << 1), n]) for n in lengths)
        self.check_runs(stream + bytes([32]),
                        b"".join(bytes([n])*n for n in lengths))


if __name__ == "__main__":
    unittest.main()
