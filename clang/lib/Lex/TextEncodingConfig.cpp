//===--- TextEncodingConfig.cpp -------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "clang/Lex/TextEncodingConfig.h"
#include "clang/Basic/DiagnosticDriver.h"

using namespace llvm;

llvm::TextEncodingConverter *
TextEncodingConfig::getConverter(ConversionAction Action) const {
  switch (Action) {
  case CA_FromInputEncoding:
    return FromInputEncodingConverter.get();
  default:
    return nullptr;
  }
}

llvm::TextEncodingConverter *
TextEncodingConfig::getFromFiletagEncodingConverter(TextEncodingConfig &TEC,
                                                    StringRef FiletagEncoding) {
  auto Iter = TEC.FromFiletagEncodingConverters.find(FiletagEncoding);
  if (Iter != TEC.FromFiletagEncodingConverters.end()) {
    return Iter->second.get();
  }
  return nullptr;
}

llvm::TextEncodingConverter *
TextEncodingConfig::createAndInsertFromFiletagEncodingConverter(TextEncodingConfig &TEC,
                                                                StringRef FiletagEncoding,
                                                                clang::DiagnosticsEngine &Diag) {
  llvm::TextEncodingConverter *Converter = getFromFiletagtEncodingConverter(TEC, FiletagEncoding);
  if (Converter)
    return Converter;

  const char *UTF8 = "UTF-8";
  // Create a converter between the input and internal encodings
  if (FiletagEncoding != UTF8) {
    ErrorOr<TextEncodingConverter> ErrorOrConverter =
        llvm::TextEncodingConverter::create(FiletagEncoding, UTF8);
    if (!ErrorOrConverter) {
      Diag.Report(clang::diag::err_drv_invalid_value)
          << "Filetag encoding" << FiletagEncoding;
      return nullptr;
    } else {
      auto FromFiletagEncodingConverter = std::make_unique<llvm::TextEncodingConverter>(
          std::move(*ErrorOrConverter));
      llvm::TextEncodingConverter *Result = FromFiletagEncodingConverter.get();
      TEC.FromFiletagEncodingConverters.insert_or_assign(FiletagEncoding, std::move(FromFiletagEncodingConverter));
      return Result;
    }
  }
  return nullptr;
}
