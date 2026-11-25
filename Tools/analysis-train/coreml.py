"""Small dense networks written out as Core ML models, and run back through Core ML to check them.

coremltools 9.0 on Python 3.14 installs without its native libraries, so it can't write an ML Program or an
.mlpackage (both need its BlobWriter), and it can't run a model from Python. It can still build a NeuralNetwork
spec in plain protobuf, which is all a model of a few dense layers needs, and Xcode's `coremlcompiler` compiles
that to the same `.mlmodelc` the app loads either way. The check runs the compiled model through Core ML itself,
from Swift, as the app will (check_model.swift).
"""

import contextlib
import io
import json
import logging
import os
import subprocess

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))


def write_dense(path, layers, input_name, input_size, output_name, output_size, final, metadata, description):
    """Writes a NeuralNetwork .mlmodel: `layers` is [(W (out, in), b (out,), activation)], activation 'relu' or
    None; `final` is 'softmax' or 'sigmoid', applied to the last layer's output. Float32 throughout."""
    # Its import complains about every native library it lacks (above); none is needed here.
    logging.getLogger("coremltools").setLevel(logging.ERROR)
    with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
        import coremltools as ct
        from coremltools.models import datatypes
        from coremltools.models.neural_network import NeuralNetworkBuilder

    builder = NeuralNetworkBuilder(
        [(input_name, datatypes.Array(input_size))], [(output_name, datatypes.Array(output_size))],
        disable_rank5_shape_mapping=True,
    )
    blob = input_name
    for i, (w, b, activation) in enumerate(layers):
        w = np.asarray(w, dtype=np.float32)
        b = np.asarray(b, dtype=np.float32)
        out = f"dense{i}"
        builder.add_inner_product(
            f"dense{i}", W=w, b=b, input_channels=w.shape[1], output_channels=w.shape[0], has_bias=True,
            input_name=blob, output_name=out,
        )
        blob = out
        if activation == "relu":
            builder.add_activation(f"relu{i}", "RELU", input_name=blob, output_name=f"relu{i}")
            blob = f"relu{i}"
    if final == "softmax":
        builder.add_softmax_nd("softmax", input_name=blob, output_name=output_name, axis=-1)
    elif final == "sigmoid":
        builder.add_activation("sigmoid", "SIGMOID", input_name=blob, output_name=output_name)
    else:
        raise ValueError(final)
    spec = builder.spec
    spec.description.metadata.shortDescription = description
    spec.description.metadata.author = "Starhop (Tools/analysis-train)"
    for key, value in metadata.items():
        spec.description.metadata.userDefined[key] = str(value)
    ct.models.utils.save_spec(spec, path)


def compile_model(mlmodel, out_dir):
    """`xcrun coremlcompiler compile`, returning the .mlmodelc path."""
    os.makedirs(out_dir, exist_ok=True)
    subprocess.run(["xcrun", "coremlcompiler", "compile", mlmodel, out_dir], check=True, capture_output=True)
    return os.path.join(out_dir, os.path.splitext(os.path.basename(mlmodel))[0] + ".mlmodelc")


def run_compiled(mlmodelc, input_name, output_name, rows, work_dir):
    """Runs rows through the compiled model with Core ML on the CPU (check_model.swift). Returns (outputs, metadata)."""
    os.makedirs(work_dir, exist_ok=True)
    stem = os.path.splitext(os.path.basename(mlmodelc))[0]
    inputs = os.path.join(work_dir, f"{stem}-check-in.json")
    outputs = os.path.join(work_dir, f"{stem}-check-out.json")
    with open(inputs, "w") as f:
        json.dump([[float(v) for v in row] for row in rows], f)
    done = subprocess.run(
        [os.path.join(REPO, "Tools", "time-limit.sh"), "300", "xcrun", "swift", os.path.join(HERE, "check_model.swift"),
         mlmodelc, input_name, output_name, inputs, outputs],
        check=True, capture_output=True, text=True,
    )
    metadata = dict(line.split("=", 1) for line in done.stdout.splitlines() if "=" in line)
    with open(outputs) as f:
        return np.asarray(json.load(f), dtype=np.float64), metadata
