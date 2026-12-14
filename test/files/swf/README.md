Generated test files:

* `test-lzma.swf`: the header of `compressed.swf` (its size, frame rate, and frame count) followed by an End tag, compressed with LZMA (a `ZWS` file) by Python's `lzma` module. The devcontainer has no LZMA encoder, so it can't be made when the tests run.
