//===-- Sanitizer.h - Host-side GPU sanitizer reporting ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef OFFLOAD_PLUGINS_NEXTGEN_COMMON_SANITIZER_H
#define OFFLOAD_PLUGINS_NEXTGEN_COMMON_SANITIZER_H

#include "sanitizer/gpu_sanitizer.h"

namespace llvm::omp::target {
namespace plugin {
struct GenericDeviceTy;
} // namespace plugin

/// Symbolize and print one GPU UndefinedBehaviorSanitizer diagnostic against
/// \p Device's loaded images, in a format reminiscent of the host sanitizers.
void reportGPUUBSan(plugin::GenericDeviceTy &Device,
                    const __ubsan_gpu_report &Report);

} // namespace llvm::omp::target

#endif // OFFLOAD_PLUGINS_NEXTGEN_COMMON_SANITIZER_H
