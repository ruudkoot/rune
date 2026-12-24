# structure NnConv

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NnConv**

|  |  |
| --- | --- |
| Signature | [`NN_CONV`](../sig/NN_CONV.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/nn/nn\_conv.sml](../../../../lib/nn/nn_conv.sml) |

## Synopsis

```sml
structure NnConv :> NN_CONV
```

1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D
spatial upsampling with fused `im2col`/[`Blas.gemm`](../../tensor/sig/BLAS.md#val-gemm) forward and `col2im` adjoints.

## Members

What each means is on [`NN_CONV`](../sig/NN_CONV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`adaptiveAvgPool1d`](../sig/NN_CONV.md#val-adaptiveavgpool1d) | `{outputLen : int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`adaptiveAvgPool1dFn`](../sig/NN_CONV.md#val-adaptiveavgpool1dfn) | `{outputLen : int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`adaptiveAvgPool2d`](../sig/NN_CONV.md#val-adaptiveavgpool2d) | `{outputSize : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`adaptiveAvgPool2dFn`](../sig/NN_CONV.md#val-adaptiveavgpool2dfn) | `{outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`avgPool1d`](../sig/NN_CONV.md#val-avgpool1d) | `{ceilMode : bool, countIncludePad : bool, kernel : int, padding : int, stride : int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`avgPool1dFn`](../sig/NN_CONV.md#val-avgpool1dfn) | `{ceilMode : bool, countIncludePad : bool, kernel : int, padding : int, stride : int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`avgPool2d`](../sig/NN_CONV.md#val-avgpool2d) | `{ceilMode : bool, countIncludePad : bool, kernel : int * int, padding : int * int, stride : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`avgPool2dFn`](../sig/NN_CONV.md#val-avgpool2dfn) | `{ceilMode : bool, countIncludePad : bool, kernel : int * int, padding : int * int, stride : int * int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`conv1d`](../sig/NN_CONV.md#val-conv1d) | `{bias : bool, dilation : int, groups : int, inChannels : int, kernelSize : int, outChannels : int, padding : int, stride : int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`conv1dFn`](../sig/NN_CONV.md#val-conv1dfn) | `{dilation : int, groups : int, padding : int, stride : int} -> {bias : 'a Autograd.var option, input : 'a Autograd.var, weight : 'a Autograd.var} -> 'a Autograd.var` |
| val | [`conv2d`](../sig/NN_CONV.md#val-conv2d) | `{bias : bool, dilation : int * int, groups : int, inChannels : int, kernelSize : int * int, outChannels : int, padding : int * int, stride : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`conv2dFn`](../sig/NN_CONV.md#val-conv2dfn) | `{dilation : int * int, groups : int, padding : int * int, stride : int * int} -> {bias : 'a Autograd.var option, input : 'a Autograd.var, weight : 'a Autograd.var} -> 'a Autograd.var` |
| val | [`conv3d`](../sig/NN_CONV.md#val-conv3d) | `{bias : bool, dilation : int * int * int, groups : int, inChannels : int, kernelSize : int * int * int, outChannels : int, padding : int * int * int, stride : int * int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`conv3dFn`](../sig/NN_CONV.md#val-conv3dfn) | `{dilation : int * int * int, groups : int, padding : int * int * int, stride : int * int * int} -> {bias : 'a Autograd.var option, input : 'a Autograd.var, weight : 'a Autograd.var} -> 'a Autograd.var` |
| val | [`convTranspose1d`](../sig/NN_CONV.md#val-convtranspose1d) | `{bias : bool, dilation : int, groups : int, inChannels : int, kernelSize : int, outChannels : int, outputPadding : int, padding : int, stride : int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`convTranspose1dFn`](../sig/NN_CONV.md#val-convtranspose1dfn) | `{dilation : int, groups : int, outputPadding : int, padding : int, stride : int} -> {bias : 'a Autograd.var option, input : 'a Autograd.var, weight : 'a Autograd.var} -> 'a Autograd.var` |
| val | [`convTranspose2d`](../sig/NN_CONV.md#val-convtranspose2d) | `{bias : bool, dilation : int * int, groups : int, inChannels : int, kernelSize : int * int, outChannels : int, outputPadding : int * int, padding : int * int, stride : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`convTranspose2dFn`](../sig/NN_CONV.md#val-convtranspose2dfn) | `{dilation : int * int, groups : int, outputPadding : int * int, padding : int * int, stride : int * int} -> {bias : 'a Autograd.var option, input : 'a Autograd.var, weight : 'a Autograd.var} -> 'a Autograd.var` |
| val | [`maxPool1d`](../sig/NN_CONV.md#val-maxpool1d) | `{ceilMode : bool, dilation : int, kernel : int, padding : int, stride : int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`maxPool1dFn`](../sig/NN_CONV.md#val-maxpool1dfn) | `{ceilMode : bool, dilation : int, kernel : int, padding : int, stride : int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`maxPool2d`](../sig/NN_CONV.md#val-maxpool2d) | `{ceilMode : bool, dilation : int * int, kernel : int * int, padding : int * int, stride : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`maxPool2dFn`](../sig/NN_CONV.md#val-maxpool2dfn) | `{ceilMode : bool, dilation : int * int, kernel : int * int, padding : int * int, stride : int * int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`upsampleBilinear2d`](../sig/NN_CONV.md#val-upsamplebilinear2d) | `{alignCorners : bool, outputSize : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`upsampleBilinear2dFn`](../sig/NN_CONV.md#val-upsamplebilinear2dfn) | `{alignCorners : bool, outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var` |
| val | [`upsampleNearest2d`](../sig/NN_CONV.md#val-upsamplenearest2d) | `{outputSize : int * int} -> {apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t, init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen}` |
| val | [`upsampleNearest2dFn`](../sig/NN_CONV.md#val-upsamplenearest2dfn) | `{outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var` |

---

<sub>Generated by runedoc from lib/nn/nn\_conv.sml; do not edit.</sub>
