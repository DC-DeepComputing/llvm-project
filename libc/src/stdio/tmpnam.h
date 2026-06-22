//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Declaration of tmpnam, a POSIX function that generate a string that is a
/// valid pathname that does not name an existing file. The function is
/// potentially capable of generating {TMP_MAX} different strings, but any or
/// all of them may already be in use by existing files and thus not be suitable
/// return values.
///
/// The tmpnam() function generates a different string each time it is called
/// from the same process, up to {TMP_MAX} times. If it is called more than
/// {TMP_MAX} times, the behavior is implementation-defined. The implementation
/// shall behave as if no function defined in this volume of POSIX.1-2024 calls
/// tmpnam(). If called with a null pointer argument, the tmpnam() function need
/// not be See:
/// https://pubs.opengroup.org/onlinepubs/9799919799/functions/tmpnam.html
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIBC_SRC_STDIO_TMPNAM_H
#define LLVM_LIBC_SRC_STDIO_TMPNAM_H

#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

char *tmpnam(char *s);

} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_SRC_STDIO_TMPNAM_H
