// SPDX-License-Identifier: GPL-3.0-only
//
//  bookmark.h
//  Facet
//
//  Ported from blobswap (https://github.com/rooootdev/blobswap),
//  Copyright (C) 2026 ruter, licensed under GPL-3.0.
//

#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

bool bm_replace_fpid(const uint8_t *bm, size_t bm_len, const char *fpid, uint8_t **out_bm, size_t *out_len);
