// RUN: mlir-opt %s -transform-interpreter -canonicalize -cse -split-input-file --verify-diagnostics | FileCheck %s

// Perfect scalable tiling - scalable tile sizes equal scalable inner
// tiles. Outer sizes of the tiled unpack should be 1's.

// CHECK-LABEL: func.func @perfect_CKkc_to_KC_scalable
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK-SAME:            tensor<1x1x?x?xf32> -> tensor<?x?xf32>
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             tensor.insert_slice %[[UNPACK]]
// CHECK:         return %[[RES]]
func.func @perfect_CKkc_to_KC_scalable(%source: tensor<32x4x?x?xf32>, %dest: tensor<?x?xf32>) -> tensor<?x?xf32> {
  %c2 = arith.constant 2 : index
  %c4 = arith.constant 4 : index
  %vscale = vector.vscale
  %c2_vscale = arith.muli %c2, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %0 = linalg.unpack %source outer_dims_perm = [1, 0] inner_dims_pos = [0, 1]
      inner_tiles = [%c2_vscale, %c4_vscale] into %dest
      : tensor<32x4x?x?xf32> -> tensor<?x?xf32>
  return %0 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
      %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
      %1, %loops:2 = transform.structured.tile_using_for %0 tile_sizes [[2], [4]]
          {inner_tile_alignments = array<i64: 2, 2>}
          : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
      transform.yield
  }
}

// -----

// Aligned scalable tiling - scalable tile sizes ([16] = 16*vscale, [8] =
// 8*vscale) that are integer multiples of the scalable inner tiles (2x 8*vscale
// and 2x 4*vscale), so tiling is aligned and the tiled unpack needs no trailing
// remainder slice.

// CHECK-LABEL: func.func @NCnc_to_NC_scalable_aligned
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK-SAME:            tensor<?x?x?x?xf32> -> tensor<?x?xf32>
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             tensor.insert_slice %[[UNPACK]]
// CHECK:         return %[[RES]]
func.func @NCnc_to_NC_scalable_aligned(%source: tensor<4x8x?x?xf32>, %dest: tensor<?x?xf32>) -> tensor<?x?xf32> {
  %c8 = arith.constant 8 : index
  %c4 = arith.constant 4 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %0 = linalg.unpack %source inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %dest
      : tensor<4x8x?x?xf32> -> tensor<?x?xf32>
  return %0 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
      %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
      %1, %loops:2 = transform.structured.tile_using_for %0 tile_sizes [[16], [8]]
          {inner_tile_alignments = array<i64: 1, 1>}
          : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
      transform.yield
  }
}

// -----

// Unaligned scalable tiling - static tile sizes not aligned to scalable
// inner tiles.

// CHECK-LABEL: func.func @NCnc_to_NC_scalable_unaligned
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK-SAME:            tensor<?x?x?x?xf32> -> tensor<?x?xf32>
// CHECK:             %[[EXTRACT:.*]] = tensor.extract_slice %[[UNPACK]]
// CHECK:             tensor.insert_slice %[[EXTRACT]]
// CHECK:         return %[[RES]]
func.func @NCnc_to_NC_scalable_unaligned(%source: tensor<4x8x?x?xf32>, %dest: tensor<?x?xf32>) -> tensor<?x?xf32> {
  %c8 = arith.constant 8 : index
  %c4 = arith.constant 4 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %0 = linalg.unpack %source inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %dest
      : tensor<4x8x?x?xf32> -> tensor<?x?xf32>
  return %0 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
      %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
      %1, %loops:2 = transform.structured.tile_using_for %0 tile_sizes [7, 5] : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
      transform.yield
  }
}

// -----

// Producer fusion - linalg.unpack with scalable inner tiles fused as a producer
// into an elementwise consumer that is tiled with scalable tile
// sizes that are an integer multiple of the inner tiles (16*vscale of 8*vscale,
// 8*vscale of 4*vscale). `Multiple` hint is passed accordingly.

// CHECK-LABEL: func.func @unpack_elemwise_scalable_multiple
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// Multiple (not Equal): outer dims stay dynamic (ceilDiv), not collapsed to 1.
// CHECK-SAME:            tensor<?x?x?x?xf32> -> tensor<?x?xf32>
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             linalg.exp ins(%[[UNPACK]]
// CHECK:         return %[[RES]]
func.func @unpack_elemwise_scalable_multiple(%arg0: tensor<4x8x?x?xf32>, %arg1: tensor<?x?xf32>, %arg2 : index, %arg3 : index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %c16 = arith.constant 16 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %t0 = arith.muli %c16, %vscale : index
  %t1 = arith.muli %c8, %vscale : index
  %0 = tensor.empty(%arg2, %arg3) : tensor<?x?xf32>
  %1 = linalg.unpack %arg0 inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %0
      : tensor<4x8x?x?xf32> -> tensor<?x?xf32>
  %2 = linalg.exp ins(%1: tensor<?x?xf32>)
                       outs(%arg1: tensor<?x?xf32>) -> tensor<?x?xf32>
  return %2 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %exp = transform.structured.match ops{["linalg.exp"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %mulis = transform.structured.match ops{["arith.muli"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %i0, %i1, %t0h, %t1h = transform.split_handle %mulis : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op, !transform.any_op)
    %tiled, %loops:2 = transform.structured.fuse %exp tile_sizes [%t0h, %t1h] interchange [0, 1]
      {inner_tile_alignments = array<i64: 1, 1>}
      : (!transform.any_op, !transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Producer fusion - same as above but the consumer is tiled with scalable tile
// sizes equal to the unpack inner tiles (8*vscale, 4*vscale). The `Equal` hint
// collapses the fused unpack's outer dims to 1 even though the tile-size and
// inner-tile SSA values are not provably equal.

// CHECK-LABEL: func.func @unpack_elemwise_scalable_equal
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK-SAME:            tensor<1x1x?x?xf32> -> tensor<?x?xf32>
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             linalg.exp ins(%[[UNPACK]]
// CHECK:         return %[[RES]]
func.func @unpack_elemwise_scalable_equal(%arg0: tensor<4x8x?x?xf32>, %arg1: tensor<?x?xf32>, %arg2 : index, %arg3 : index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %t0 = arith.muli %c8, %vscale : index
  %t1 = arith.muli %c4, %vscale : index
  %0 = tensor.empty(%arg2, %arg3) : tensor<?x?xf32>
  %1 = linalg.unpack %arg0 inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %0
      : tensor<4x8x?x?xf32> -> tensor<?x?xf32>
  %2 = linalg.exp ins(%1: tensor<?x?xf32>)
                       outs(%arg1: tensor<?x?xf32>) -> tensor<?x?xf32>
  return %2 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %exp = transform.structured.match ops{["linalg.exp"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %mulis = transform.structured.match ops{["arith.muli"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %i0, %i1, %t0h, %t1h = transform.split_handle %mulis : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op, !transform.any_op)
    %tiled, %loops:2 = transform.structured.fuse %exp tile_sizes [%t0h, %t1h] interchange [0, 1]
      {inner_tile_alignments = array<i64: 2, 2>}
      : (!transform.any_op, !transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Producer fusion with a transposing consumer. `inner_tile_alignments` is a 
// caller-asserted hint indexed in the unpack's dest-dim order, so the caller
// must arrange it for the transpose.

// CHECK-LABEL: func.func @unpack_transposed_consumer_scalable
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[SRC:.*]] = tensor.extract_slice
// CHECK-SAME:            tensor<2x4x?x?xf32> to tensor<?x1x?x?xf32>
// CHECK:             %[[UNPACK:.*]] = linalg.unpack %[[SRC]]
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             linalg.generic
// CHECK:         return %[[RES]]
func.func @unpack_transposed_consumer_scalable(%arg0: tensor<2x4x?x?xf32>, %out: tensor<?x?xf32>, %d0: index, %d1: index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %c16 = arith.constant 16 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %t0 = arith.muli %c4, %vscale : index
  %t1 = arith.muli %c16, %vscale : index
  %0 = tensor.empty(%d0, %d1) : tensor<?x?xf32>
  %unpack = linalg.unpack %arg0 inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %0
      : tensor<2x4x?x?xf32> -> tensor<?x?xf32>
  // Consumer reads %unpack transposed.
  %1 = linalg.generic {indexing_maps = [affine_map<(d0, d1) -> (d1, d0)>,
                                        affine_map<(d0, d1) -> (d0, d1)>],
                       iterator_types = ["parallel", "parallel"]}
       ins(%unpack : tensor<?x?xf32>) outs(%out : tensor<?x?xf32>) {
    ^bb0(%in: f32, %o: f32):
      linalg.yield %in : f32
  } -> tensor<?x?xf32>
  return %1 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %gen = transform.structured.match ops{["linalg.generic"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %mulis = transform.structured.match ops{["arith.muli"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %i0, %i1, %h0, %h1 = transform.split_handle %mulis
        : (!transform.any_op) -> (!transform.any_op, !transform.any_op,
                                  !transform.any_op, !transform.any_op)
    // Hint indexed in the unpack's dest-dim order: dim0 Multiple, dim1 Equal.
    %tiled, %loops:2 = transform.structured.fuse %gen tile_sizes [%h0, %h1]
        {inner_tile_alignments = array<i64: 1, 2>}
        : (!transform.any_op, !transform.any_op, !transform.any_op)
        -> (!transform.any_op, !transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Consumer fusion - linalg.unpack with scalable inner tiles fused as a
// consumer into an scf.for loop. The loop step on the inner tile dimension
// equals the unpack inner tile size (8*vscale), so fusion succeeds.

#map = affine_map<(d0, d1) -> (d0, d1)>
// CHECK-LABEL: func.func @fuse_scalable_unpack_consumer
// CHECK-SAME:      %[[ARG0:.+]]: tensor<32x?xf32>, %[[ARG1:.+]]: tensor<32x?xf32>, %[[ARG2:.+]]: tensor<32x?xf32>
//      CHECK:    %[[VSCALE:.*]] = vector.vscale
//      CHECK:    %[[C8_VSCALE:.*]] = arith.muli %[[VSCALE]], %{{.*}} : index
//      CHECK:    %[[RES:.*]]:2 = scf.for {{.*}} step %[[C8_VSCALE]]
// CHECK-SAME:        iter_args(%{{.*}} = %[[ARG2]], %{{.*}} = %{{.*}})
//      CHECK:      %[[GENERIC:.*]] = linalg.generic
//      CHECK:      %[[UNPACK:.*]] = linalg.unpack %[[GENERIC]]
// CHECK-SAME:          inner_tiles = [%[[C8_VSCALE]]]
//      CHECK:      scf.yield {{.*}}, %{{.*}} :
//      CHECK:    return %[[RES]]#1
func.func @fuse_scalable_unpack_consumer(
    %arg0: tensor<32x?xf32>, %arg1: tensor<32x?xf32>,
    %arg2: tensor<32x?xf32>) -> tensor<?xf32> {
  %c0 = arith.constant 0 : index
  %c1 = arith.constant 1 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %dim1 = tensor.dim %arg2, %c1 : tensor<32x?xf32>

  %0 = scf.for %iv = %c0 to %dim1 step %c8_vscale iter_args(%out = %arg2) -> (tensor<32x?xf32>) {
    %extracted = tensor.extract_slice %out[0, %iv] [32, %c8_vscale] [1, 1]
        : tensor<32x?xf32> to tensor<32x?xf32>
    %computed = linalg.generic {
        indexing_maps = [#map, #map, #map],
        iterator_types = ["parallel", "parallel"]}
        ins(%arg0, %arg1 : tensor<32x?xf32>, tensor<32x?xf32>)
        outs(%extracted : tensor<32x?xf32>) {
      ^bb0(%in0: f32, %in1: f32, %out_elem: f32):
        %mul = arith.mulf %in0, %in1 : f32
        linalg.yield %mul : f32
    } -> tensor<32x?xf32>
    %inserted = tensor.insert_slice %computed into %out[0, %iv] [32, %c8_vscale] [1, 1]
        : tensor<32x?xf32> into tensor<32x?xf32>
    scf.yield %inserted : tensor<32x?xf32>
  }

  %output = tensor.empty(%dim1) : tensor<?xf32>
  %unpack = linalg.unpack %0 outer_dims_perm = [0]
      inner_dims_pos = [0] inner_tiles = [%c8_vscale]
      into %output : tensor<32x?xf32> -> tensor<?xf32>
  return %unpack : tensor<?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %unpack = transform.structured.match ops{["linalg.unpack"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %loop = transform.structured.match ops{["scf.for"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %a, %b = transform.test.fuse_consumer %unpack into (%loop)
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Consumer fusion (negative) - linalg.unpack with scalable inner tiles and no
// alignment hint. Without a hint equality is not statically provable
// and fusion falls through to failure.

#map = affine_map<(d0, d1) -> (d0, d1)>
func.func @fuse_scalable_unpack_consumer_mismatch(
    %arg0: tensor<32x?xf32>, %arg1: tensor<32x?xf32>,
    %arg2: tensor<32x?xf32>) -> tensor<?xf32> {
  %c0 = arith.constant 0 : index
  %c1 = arith.constant 1 : index
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c4_vscale = arith.muli %c4, %vscale : index
  %c8_vscale = arith.muli %c8, %vscale : index
  %dim1 = tensor.dim %arg2, %c1 : tensor<32x?xf32>

  %0 = scf.for %iv = %c0 to %dim1 step %c4_vscale iter_args(%out = %arg2) -> (tensor<32x?xf32>) {
    %extracted = tensor.extract_slice %out[0, %iv] [32, %c4_vscale] [1, 1]
        : tensor<32x?xf32> to tensor<32x?xf32>
    %computed = linalg.generic {
        indexing_maps = [#map, #map, #map],
        iterator_types = ["parallel", "parallel"]}
        ins(%arg0, %arg1 : tensor<32x?xf32>, tensor<32x?xf32>)
        outs(%extracted : tensor<32x?xf32>) {
      ^bb0(%in0: f32, %in1: f32, %out_elem: f32):
        %mul = arith.mulf %in0, %in1 : f32
        linalg.yield %mul : f32
    } -> tensor<32x?xf32>
    %inserted = tensor.insert_slice %computed into %out[0, %iv] [32, %c4_vscale] [1, 1]
        : tensor<32x?xf32> into tensor<32x?xf32>
    scf.yield %inserted : tensor<32x?xf32>
  }

  %output = tensor.empty(%dim1) : tensor<?xf32>
  // expected-error @below {{'linalg.unpack' op failed to fuse consumer of slice}}
  %unpack = linalg.unpack %0 outer_dims_perm = [0]
      inner_dims_pos = [0] inner_tiles = [%c8_vscale]
      into %output : tensor<32x?xf32> -> tensor<?xf32>
  return %unpack : tensor<?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %unpack = transform.structured.match ops{["linalg.unpack"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %loop = transform.structured.match ops{["scf.for"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %a, %b = transform.test.fuse_consumer %unpack into (%loop)
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Standalone tiling (static contradiction) - the loop tile sizes (7, 5) are
// statically unequal to the inner tiles (8, 4), so an `Equal` hint must be
// ignored and the unpack remainder slice must survive.

// CHECK-LABEL: func.func @unpack_static_contradicting_equal_hint
// CHECK:         scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK:             %[[EXTRACT:.*]] = tensor.extract_slice %[[UNPACK]]
// CHECK:             tensor.insert_slice %[[EXTRACT]]
func.func @unpack_static_contradicting_equal_hint(%source: tensor<?x?x8x4xf32>, %dest: tensor<?x?xf32>) -> tensor<?x?xf32> {
  %0 = linalg.unpack %source inner_dims_pos = [0, 1] inner_tiles = [8, 4]
      into %dest : tensor<?x?x8x4xf32> -> tensor<?x?xf32>
  return %0 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %1, %loops:2 = transform.structured.tile_using_for %0 tile_sizes [7, 5]
        {inner_tile_alignments = array<i64: 2, 2>}
        : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Consumer fusion (negative, static contradiction) - the loop step (4) and the
// unpack inner tile (8) are statically unequal, so an `Equal` hint must be
// ignored and the consumer cannot be fused.

#map_static = affine_map<(d0, d1, d2) -> (d0, d1, d2)>
func.func @fuse_unpack_consumer_static_contradicting_equal_hint(
    %arg0: tensor<4x16x8xf32>, %arg1: tensor<4x16x8xf32>,
    %arg2: tensor<4x16x8xf32>) -> tensor<32x16xf32> {
  %c0 = arith.constant 0 : index
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index

  %0 = scf.for %iv = %c0 to %c8 step %c4 iter_args(%out = %arg2) -> (tensor<4x16x8xf32>) {
    %ext_out = tensor.extract_slice %out[0, 0, %iv] [4, 16, 4] [1, 1, 1]
        : tensor<4x16x8xf32> to tensor<4x16x4xf32>
    %ext_a = tensor.extract_slice %arg0[0, 0, %iv] [4, 16, 4] [1, 1, 1]
        : tensor<4x16x8xf32> to tensor<4x16x4xf32>
    %ext_b = tensor.extract_slice %arg1[0, 0, %iv] [4, 16, 4] [1, 1, 1]
        : tensor<4x16x8xf32> to tensor<4x16x4xf32>
    %computed = linalg.generic {
        indexing_maps = [#map_static, #map_static, #map_static],
        iterator_types = ["parallel", "parallel", "parallel"]}
        ins(%ext_a, %ext_b : tensor<4x16x4xf32>, tensor<4x16x4xf32>)
        outs(%ext_out : tensor<4x16x4xf32>) {
      ^bb0(%in0: f32, %in1: f32, %out_elem: f32):
        %mul = arith.mulf %in0, %in1 : f32
        linalg.yield %mul : f32
    } -> tensor<4x16x4xf32>
    %inserted = tensor.insert_slice %computed into %out[0, 0, %iv] [4, 16, 4] [1, 1, 1]
        : tensor<4x16x4xf32> into tensor<4x16x8xf32>
    scf.yield %inserted : tensor<4x16x8xf32>
  }

  %output = tensor.empty() : tensor<32x16xf32>
  // expected-error @below {{'linalg.unpack' op failed to fuse consumer of slice}}
  %unpack = linalg.unpack %0 inner_dims_pos = [0] inner_tiles = [8]
      into %output : tensor<4x16x8xf32> -> tensor<32x16xf32>
  return %unpack : tensor<32x16xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %unpack = transform.structured.match ops{["linalg.unpack"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %loop = transform.structured.match ops{["scf.for"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %a, %b = transform.test.fuse_consumer %unpack into (%loop) {inner_tile_alignments = array<i64: 2, 0>}
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Consumer fusion (negative) - the loop step (16*vscale) is a non-unit multiple
// of the unpack inner tile (8*vscale), so the inner dim is genuinely tiled. Only
// `Equal` is meaningful for an unpack consumer's inner dim; a `Multiple` hint is
// not sufficient, so fusion must still fail.

#map = affine_map<(d0, d1) -> (d0, d1)>
func.func @fuse_scalable_unpack_consumer_multiple_hint_fails(
    %arg0: tensor<32x?xf32>, %arg1: tensor<32x?xf32>,
    %arg2: tensor<32x?xf32>) -> tensor<?xf32> {
  %c0 = arith.constant 0 : index
  %c1 = arith.constant 1 : index
  %c8 = arith.constant 8 : index
  %c16 = arith.constant 16 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c16_vscale = arith.muli %c16, %vscale : index
  %dim1 = tensor.dim %arg2, %c1 : tensor<32x?xf32>

  %0 = scf.for %iv = %c0 to %dim1 step %c16_vscale iter_args(%out = %arg2) -> (tensor<32x?xf32>) {
    %extracted = tensor.extract_slice %out[0, %iv] [32, %c16_vscale] [1, 1]
        : tensor<32x?xf32> to tensor<32x?xf32>
    %computed = linalg.generic {
        indexing_maps = [#map, #map, #map],
        iterator_types = ["parallel", "parallel"]}
        ins(%arg0, %arg1 : tensor<32x?xf32>, tensor<32x?xf32>)
        outs(%extracted : tensor<32x?xf32>) {
      ^bb0(%in0: f32, %in1: f32, %out_elem: f32):
        %mul = arith.mulf %in0, %in1 : f32
        linalg.yield %mul : f32
    } -> tensor<32x?xf32>
    %inserted = tensor.insert_slice %computed into %out[0, %iv] [32, %c16_vscale] [1, 1]
        : tensor<32x?xf32> into tensor<32x?xf32>
    scf.yield %inserted : tensor<32x?xf32>
  }

  %output = tensor.empty(%dim1) : tensor<?xf32>
  // expected-error @below {{'linalg.unpack' op failed to fuse consumer of slice}}
  %unpack = linalg.unpack %0 outer_dims_perm = [0]
      inner_dims_pos = [0] inner_tiles = [%c8_vscale]
      into %output : tensor<32x?xf32> -> tensor<?xf32>
  return %unpack : tensor<?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %unpack = transform.structured.match ops{["linalg.unpack"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %loop = transform.structured.match ops{["scf.for"]} in %arg1
        : (!transform.any_op) -> !transform.any_op
    %a, %b = transform.test.fuse_consumer %unpack into (%loop) {inner_tile_alignments = array<i64: 1>}
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Standalone tiling with a static loop tile and a scalable inner tile under an
// `Equal` hint. The tile (8/4) and the inner tile (8*vscale/4*vscale) cannot be
// related statically, so the hint is consulted and trusted as a caller
// assertion: the unpack is aligned (no trailing remainder slice).

// CHECK-LABEL: func.func @unpack_static_tile_scalable_inner_hint
// CHECK:         %[[RES:.*]] = scf.for
// CHECK:           scf.for
// CHECK:             %[[UNPACK:.*]] = linalg.unpack
// CHECK-SAME:            tensor<1x1x?x?xf32> -> tensor<?x?xf32>
// CHECK-NOT:         tensor.extract_slice %[[UNPACK]]
// CHECK:             tensor.insert_slice %[[UNPACK]]
// CHECK:         return %[[RES]]
func.func @unpack_static_tile_scalable_inner_hint(
    %source: tensor<4x8x?x?xf32>, %dest: tensor<?x?xf32>) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %0 = linalg.unpack %source inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %dest
      : tensor<4x8x?x?xf32> -> tensor<?x?xf32>
  return %0 : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    // Static tile [8, 4], scalable inner [8*vscale, 4*vscale] -> not statically
    // decidable; Equal hint -> aligned (ceilDiv), but bounded tile -> no collapse.
    %1, %loops:2 = transform.structured.tile_using_for %0 tile_sizes [8, 4]
        {inner_tile_alignments = array<i64: 2, 2>}
        : (!transform.any_op) -> (!transform.any_op, !transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Fusing a scalable `linalg.unpack` producer into a containing `scf.forall`
// with equal loop and inner tile sizes.

// CHECK-LABEL: func.func @fuse_unpack_into_containing_aligned
//       CHECK:   scf.forall
//       CHECK:     %[[UNPACK:.+]] = linalg.unpack
//  CHECK-SAME:         : tensor<1x1x?x?xf32> -> tensor<?x?xf32>
//   CHECK-NOT:     tensor.extract_slice %[[UNPACK]]
//       CHECK:     linalg.exp ins(%[[UNPACK]]
func.func @fuse_unpack_into_containing_aligned(
    %src: tensor<?x?x?x?xf32>, %unpack_empty: tensor<?x?xf32>,
    %out: tensor<?x?xf32>, %ub0: index, %ub1: index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %unpack = linalg.unpack %src inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %unpack_empty
      : tensor<?x?x?x?xf32> -> tensor<?x?xf32>
  %res = scf.forall (%i, %j) = (0, 0) to (%ub0, %ub1) step (%c8_vscale, %c4_vscale)
      shared_outs(%o = %out) -> (tensor<?x?xf32>) {
    %slice = tensor.extract_slice %unpack[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
        : tensor<?x?xf32> to tensor<?x?xf32>
    %oslice = tensor.extract_slice %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
        : tensor<?x?xf32> to tensor<?x?xf32>
    %0 = linalg.exp ins(%slice : tensor<?x?xf32>) outs(%oslice : tensor<?x?xf32>) -> tensor<?x?xf32>
    scf.forall.in_parallel {
      tensor.parallel_insert_slice %0 into %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
          : tensor<?x?xf32> into tensor<?x?xf32>
    }
  }
  return %res : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %1 = transform.structured.match ops{["scf.forall"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %fused, %newc = transform.structured.fuse_into_containing_op %0 into %1
        {inner_tile_alignments = array<i64: 2, 2>}
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// Same fusion WITHOUT the hint: the producer falls back to the general (unaligned)
// tiling, which over-allocates the unpacked tile (`tensor<?x?x?x?xf32>` source) and
// recovers the needed slice with a trailing `tensor.extract_slice` on the result.

// CHECK-LABEL: func.func @fuse_unpack_into_containing_unaligned
//       CHECK:   scf.forall
//       CHECK:     %[[UNPACK:.+]] = linalg.unpack
//  CHECK-SAME:         : tensor<?x?x?x?xf32> -> tensor<?x?xf32>
//       CHECK:     tensor.extract_slice %[[UNPACK]]
func.func @fuse_unpack_into_containing_unaligned(
    %src: tensor<?x?x?x?xf32>, %unpack_empty: tensor<?x?xf32>,
    %out: tensor<?x?xf32>, %ub0: index, %ub1: index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %unpack = linalg.unpack %src inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %unpack_empty
      : tensor<?x?x?x?xf32> -> tensor<?x?xf32>
  %res = scf.forall (%i, %j) = (0, 0) to (%ub0, %ub1) step (%c8_vscale, %c4_vscale)
      shared_outs(%o = %out) -> (tensor<?x?xf32>) {
    %slice = tensor.extract_slice %unpack[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
        : tensor<?x?xf32> to tensor<?x?xf32>
    %oslice = tensor.extract_slice %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
        : tensor<?x?xf32> to tensor<?x?xf32>
    %0 = linalg.exp ins(%slice : tensor<?x?xf32>) outs(%oslice : tensor<?x?xf32>) -> tensor<?x?xf32>
    scf.forall.in_parallel {
      tensor.parallel_insert_slice %0 into %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
          : tensor<?x?xf32> into tensor<?x?xf32>
    }
  }
  return %res : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %1 = transform.structured.match ops{["scf.forall"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %fused, %newc = transform.structured.fuse_into_containing_op %0 into %1
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}

// -----

// The hint also reaches the block-argument fusion path: when the producer is the
// `scf.forall` init (used through the block argument rather than via a direct
// extract use), `inner_tile_alignments` still yields the aligned tiling.

// CHECK-LABEL: func.func @fuse_unpack_through_block_arg_aligned
//       CHECK:   scf.forall
//       CHECK:     %[[UNPACK:.+]] = linalg.unpack
//  CHECK-SAME:         : tensor<1x1x?x?xf32> -> tensor<?x?xf32>
//   CHECK-NOT:     tensor.extract_slice %[[UNPACK]]
//       CHECK:     linalg.exp ins(%[[UNPACK]]
func.func @fuse_unpack_through_block_arg_aligned(
    %src: tensor<?x?x?x?xf32>, %unpack_empty: tensor<?x?xf32>,
    %ub0: index, %ub1: index) -> tensor<?x?xf32> {
  %c4 = arith.constant 4 : index
  %c8 = arith.constant 8 : index
  %vscale = vector.vscale
  %c8_vscale = arith.muli %c8, %vscale : index
  %c4_vscale = arith.muli %c4, %vscale : index
  %unpack = linalg.unpack %src inner_dims_pos = [0, 1]
      inner_tiles = [%c8_vscale, %c4_vscale] into %unpack_empty
      : tensor<?x?x?x?xf32> -> tensor<?x?xf32>
  %res = scf.forall (%i, %j) = (0, 0) to (%ub0, %ub1) step (%c8_vscale, %c4_vscale)
      shared_outs(%o = %unpack) -> (tensor<?x?xf32>) {
    %slice = tensor.extract_slice %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
        : tensor<?x?xf32> to tensor<?x?xf32>
    %0 = linalg.exp ins(%slice : tensor<?x?xf32>) outs(%slice : tensor<?x?xf32>) -> tensor<?x?xf32>
    scf.forall.in_parallel {
      tensor.parallel_insert_slice %0 into %o[%i, %j] [%c8_vscale, %c4_vscale] [1, 1]
          : tensor<?x?xf32> into tensor<?x?xf32>
    }
  }
  return %res : tensor<?x?xf32>
}

module attributes {transform.with_named_sequence} {
  transform.named_sequence @__transform_main(%arg1: !transform.any_op {transform.readonly}) {
    %0 = transform.structured.match ops{["linalg.unpack"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %1 = transform.structured.match ops{["scf.forall"]} in %arg1 : (!transform.any_op) -> !transform.any_op
    %fused, %newc = transform.structured.fuse_into_containing_op %0 into %1
        {inner_tile_alignments = array<i64: 2, 2>}
        : (!transform.any_op, !transform.any_op) -> (!transform.any_op, !transform.any_op)
    transform.yield
  }
}
