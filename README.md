# AWS-LC FIPS Zig Reproduction

AWS-LC fails to build with `zig cc` compiler in FIPS mode.

An invalid `libbcm_c_generated_asm.a` is generated when `bcm.c` is compiled with Zig, leading to `delocate` failing with a parse error. This only happens when `-DFIPS=1` is set.

```
error while parsing "/work/build/linux-arm64-fips/cmake-build/crypto/fipsmodule/libbcm_c_generated_asm.a":
parse error near Unknown (line 1 symbol 1 - line 1 symbol 1):
""
```

I'm working with `83d85826595641bb2f23c6108f2e031fcd5cd505` commit, as that's what `aws-lc-fips-sys` `0.13.14` mentions in [`Cargo.toml`](https://docs.rs/crate/aws-lc-fips-sys/0.13.14/source/Cargo.toml).

I'm sharing a minimal reproduction of the issue: https://github.com/RafalSumislawski/aws-lc-zig-fips-repro

## Why it fails?

AWS-LC's FIPS CMakeList defines a normal static library target named [`bcm_c_generated_asm`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/CMakeLists.txt#L338-L344) from [`crypto/fipsmodule/bcm.c`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/bcm.c), adds the regular include/definition setup for that target, and sets [`COMPILE_OPTIONS "-S"`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/CMakeLists.txt#L345-L352) so the compiler emits assembly instead of an object file. As a result the `bcm.c` compile command includes both assembly-output and object/dependency flags:

```sh
zig-cc ... -S -MD -MT ... -MF ... -o bcm.c.o -c bcm.c
```

GCC/Clang tolerate this command shape and emit assembly. Zig does not produce an archive member that `delocate` can parse, so the archive starts with object-like data instead of assembly text.

The build then runs [`delocate`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/CMakeLists.txt#L367). That command passes the generated static archive with [`-a $<TARGET_FILE:bcm_c_generated_asm>`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/CMakeLists.txt#L368-L375), so `delocate` expects the archive member produced by `bcm_c_generated_asm` to be textual assembly.

## Fix?

This can either be seen as a `zig cc` issue: "`zig cc` doesn't behave exactly like clang"
Or an AWS-LC issue: "A compiler command containing `-S` as well as `-MD`/`-MT`/`-MF` is questionable, and just happens to work with clang"

I managed to build aws-lc with zig using shims that removed the surplus flags.

So this could be fixed here in aws-lc, by generating `bcm.c` textual assembly with a dedicated custom command that does not include `-c`, `-MD`, `-MT`, or `-MF`, rather than relying on the current normal CMake object/static-library compile rule plus [`COMPILE_OPTIONS "-S"`](https://github.com/aws/aws-lc/blob/83d85826595641bb2f23c6108f2e031fcd5cd505/crypto/fipsmodule/CMakeLists.txt#L351).

## Context (or why do I care about using zig here)

I'm trying to build FIPS-compliant rust AWS lambda functions using `cargo lambda`. Using zig as C compiler is the default https://www.cargo-lambda.info/guide/cross-compiling.html#cross-compiling-with-the-zig-toolchain and in my experience most reliable way of cross compiling rust lambdas across arm64/x86_64 MacOS/Linux

## Steps To Reproduce

Clone this repo

```sh
git clone https://github.com/RafalSumislawski/aws-lc-zig-fips-repro.git aws-lc-zig-fips-repro
cd aws-lc-zig-fips-repro
```

Clone the AWS-LC revision used by the Rust crate:

```sh
rm -rf aws-lc
git clone https://github.com/aws/aws-lc.git aws-lc
git -C aws-lc checkout 83d85826595641bb2f23c6108f2e031fcd5cd505
```

Confirm that the non-FIPS build succeeds:

```sh
`./scripts/docker-build-linux-arm64.sh 0`
```

Run the same build with `-DFIPS=1`:

```sh
./scripts/docker-build-linux-arm64.sh 1
```

## Result

The FIPS build fails with parse error in `delocate`:

```text
error while parsing "/work/build/linux-arm64-fips/cmake-build/crypto/fipsmodule/libbcm_c_generated_asm.a":
parse error near Unknown (line 1 symbol 1 - line 1 symbol 1):
""
```

## Side note

The script passes `-Wno-incompatible-pointer-types-discards-qualifiers` in `CFLAGS` because Zig 0.16.0 otherwise stops earlier on an unrelated warning.
