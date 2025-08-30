import argparse
import sys
from typing import Tuple, Union

from ultralytics import YOLO

# Supported export formats
ALLOWED_FORMATS = [
    "torchscript",  # PyTorch TorchScript
    "onnx",         # Open Neural Network Exchange
    "openvino",     # OpenVINO IR
    "engine",       # TensorRT engine
    "coreml",       # Apple CoreML .mlpackage
    "saved_model",  # TensorFlow SavedModel
    "pb",           # TensorFlow GraphDef
    "tflite",       # TensorFlow Lite
    "edgetpu",      # TensorFlow Edge TPU
    "tfjs",         # TensorFlow.js
    "paddle",       # PaddlePaddle
    "mnn",          # MNN
    "ncnn",         # NCNN
    "imx",          # Sony IMX500
    "rknn",         # Rockchip NPU
]


def parse_imgsz(value: str) -> Union[int, Tuple[int, int]]:
    """Parse image size as int (e.g. 640) or tuple (e.g. 640,480 or 640x480)."""
    if isinstance(value, int):
        return value
    s = value.lower().replace("x", ",").replace(" ", "")
    parts = [p for p in s.split(",") if p]
    try:
        if len(parts) == 1:
            return int(parts[0])
        if len(parts) == 2:
            h, w = int(parts[0]), int(parts[1])
            return (h, w)
    except ValueError as e:
        raise argparse.ArgumentTypeError(
            f"Invalid imgsz value '{value}'. Use '640' or '640x480'/'640,480'."
        ) from e
    raise argparse.ArgumentTypeError(
        f"Invalid imgsz value '{value}'. Use '640' or '640x480'/'640,480'."
    )


def main():
    parser = argparse.ArgumentParser(
        description="Export a YOLO model to various formats (ONNX, TensorRT, CoreML, TF, etc.)."
    )

    parser.add_argument(
        "model_path",
        type=str,
        help="Path to the YOLO model file (e.g., yolo11l.pt or path/to/best.pt)",
    )

    parser.add_argument(
        "--format",
        type=str,
        default="onnx",
        choices=ALLOWED_FORMATS,
        help=(
            "Export format. One of: " + ", ".join(ALLOWED_FORMATS) +
            " (default: onnx)"
        ),
    )
    parser.add_argument(
        "--imgsz",
        type=parse_imgsz,
        default="640",
        help=(
            "Image size. Either scalar (e.g. 640) or HxW (e.g. 640x480 or 640,480)."
        ),
    )
    parser.add_argument(
        "--device",
        type=str,
        default=None,
        help=(
            "Device to export on: e.g. '0' for CUDA:0, 'cpu', 'mps', 'dla:0'."
        ),
    )
    parser.add_argument(
        "--batch",
        type=int,
        default=1,
        help="Batch size for the exported model (where supported).",
    )

    parser.add_argument(
        "--half",
        action="store_true",
        help="Use FP16 where supported (mutually exclusive with --int8).",
    )
    parser.add_argument(
        "--int8",
        action="store_true",
        help="Enable INT8 quantisation where supported (TensorRT, OpenVINO, CoreML, TFLite).",
    )
    parser.add_argument(
        "--dynamic",
        action="store_true",
        help="Enable dynamic input shapes (ONNX, TensorRT, OpenVINO).",
    )
    parser.add_argument(
        "--simplify",
        action="store_true",
        default=True,
        help="Simplify ONNX graph (where applicable).",
    )
    parser.add_argument(
        "--opset",
        type=int,
        default=None,
        help="ONNX opset version (if not set, uses library default).",
    )
    parser.add_argument(
        "--workspace",
        type=float,
        default=None,
        help="TensorRT workspace size in GiB (None = auto).",
    )

    parser.add_argument(
        "--nms",
        action="store_true",
        help="Embed NMS into the exported model (format-dependent).",
    )
    parser.add_argument(
        "--conf",
        type=float,
        default=None,
        help="Confidence threshold for embedded NMS (if supported).",
    )
    parser.add_argument(
        "--iou",
        type=float,
        default=None,
        help="IoU threshold for embedded NMS (if supported).",
    )

    # TF / quantisation calibration helpers
    parser.add_argument(
        "--keras",
        action="store_true",
        help="Export TF SavedModel via Keras (where supported).",
    )
    parser.add_argument(
        "--optimize",
        action="store_true",
        help="Optimise TorchScript for mobile (where supported).",
    )
    parser.add_argument(
        "--data",
        type=str,
        default=None,
        help=(
            "Path to dataset YAML for INT8 calibration (required by some formats)."
        ),
    )
    parser.add_argument(
        "--fraction",
        type=float,
        default=1.0,
        help="Fraction of calibration dataset to use when --int8 is set.",
    )
    parser.add_argument(
        "--name",
        type=str,
        default=None,
        help="Optional model name for certain exporters (e.g. RKNN).",
    )

    args = parser.parse_args()

    if args.int8 and args.half:
        print("Error: --int8 and --half are mutually exclusive.", file=sys.stderr)
        sys.exit(2)
    if args.int8 and args.data is None and args.format in {"engine", "openvino", "coreml", "tflite", "imx"}:
        print(
            "Warning: --int8 used without --data. Some exporters expect a calibration dataset.",
            file=sys.stderr,
        )

    try:
        model = YOLO(args.model_path)
    except Exception as e:
        print(f"Error loading model: {e}", file=sys.stderr)
        sys.exit(1)

    export_kwargs = {
        "format": args.format,
        "imgsz": args.imgsz,
        "device": args.device,
        "batch": args.batch,
        "half": args.half,
        "int8": args.int8,
        "dynamic": args.dynamic,
        "simplify": args.simplify,
        "opset": args.opset,
        "workspace": args.workspace,
        "nms": args.nms,
        "keras": args.keras,
        "optimize": args.optimize,
        "data": args.data,
        "fraction": args.fraction,
        "name": args.name,
    }
    # NMS thresholds only if provided
    if args.conf is not None:
        export_kwargs["conf"] = args.conf
    if args.iou is not None:
        export_kwargs["iou"] = args.iou

    try:
        out = model.export(**export_kwargs)
        # Ultralytics typically returns the output path; print something helpful
        print(f"Model exported successfully: {out}")
    except Exception as e:
        print(f"Error exporting model: {e}", file=sys.stderr)
        sys.exit(3)


if __name__ == "__main__":
    main()
