import argparse
import glob
import os
import time

import cv2
from ultralytics import YOLO

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_TEST_DIR = os.path.join(BASE_DIR, "frame_uji")

PERSON_CLASS_ID = 0
VEHICLE_CLASS_LABELS = {
    1: "Sepeda",
    2: "Mobil",
    3: "Motor",
    5: "Bus",
    7: "Truk",
}
TRACK_CLASSES = [PERSON_CLASS_ID, 1, 2, 3, 5, 7]


def kumpulkan_gambar_uji(folder: str) -> list[str]:
    if not os.path.isdir(folder):
        return []
    hasil = []
    for ext in ("*.jpg", "*.jpeg", "*.png", "*.bmp"):
        hasil.extend(glob.glob(os.path.join(folder, ext)))
    return sorted(hasil)


def evaluasi_model_pada_gambar(
    model_name: str,
    image_paths: list[str],
    confs: list[float],
    imgsz: int,
    repeat: int = 5,
    is_pose: bool = False,
    min_keypoints: int = 5,
    kpt_conf: float = 0.40,
) -> list[dict]:
    model_path = model_name if os.path.isabs(model_name) else os.path.join(BASE_DIR, model_name)
    model = YOLO(model_path if os.path.exists(model_path) else model_name)

    rows = []
    # Warmup singkat
    first_img = cv2.imread(image_paths[0])
    if first_img is not None:
        model.predict(first_img, imgsz=imgsz, conf=confs[0], verbose=False)

    for img_path in image_paths:
        frame = cv2.imread(img_path)
        if frame is None:
            print(f"[SKIP] Gagal membaca gambar: {img_path}")
            continue
        nama_img = os.path.basename(img_path)

        for conf in confs:
            t_total = 0.0
            last_res = None
            for _ in range(repeat):
                t0 = time.perf_counter()
                if is_pose:
                    last_res = model.predict(frame, imgsz=imgsz, conf=conf, verbose=False)
                else:
                    last_res = model.predict(
                        frame,
                        classes=TRACK_CLASSES,
                        agnostic_nms=True,
                        imgsz=imgsz,
                        conf=conf,
                        verbose=False,
                    )
                t_total += time.perf_counter() - t0

            avg_ms = (t_total / repeat) * 1000.0
            fps = 1000.0 / avg_ms if avg_ms > 0 else 0.0

            person_confs = []
            vehicle_labels = []
            r0 = last_res[0]
            if r0.boxes is not None and len(r0.boxes) > 0:
                if is_pose and r0.keypoints is not None and r0.keypoints.conf is not None:
                    b_confs = r0.boxes.conf.cpu().numpy()
                    k_confs = r0.keypoints.conf.cpu().numpy()
                    for bc, krow in zip(b_confs, k_confs):
                        vis = sum(1 for c in krow if float(c) >= kpt_conf)
                        if vis >= min_keypoints:
                            person_confs.append(f"{float(bc):.2f}({vis}kpt)")
                else:
                    b_cls = r0.boxes.cls.int().cpu().tolist()
                    b_confs = r0.boxes.conf.cpu().tolist()
                    for cid, bc in zip(b_cls, b_confs):
                        if cid == PERSON_CLASS_ID:
                            person_confs.append(f"{bc:.2f}")
                        elif cid in VEHICLE_CLASS_LABELS:
                            vehicle_labels.append(f"{VEHICLE_CLASS_LABELS[cid]}:{bc:.2f}")

            rows.append(
                {
                    "model": os.path.basename(model_name),
                    "img": nama_img,
                    "conf": conf,
                    "person_n": len(person_confs),
                    "person_scores": person_confs,
                    "vehicles": vehicle_labels,
                    "avg_ms": avg_ms,
                    "fps": fps,
                }
            )
    return rows


def main() -> None:
    parser = argparse.ArgumentParser(description="Benchmark yolov8n vs yolov8s (dan opsional yolov8n-pose) pada frame uji")
    parser.add_argument("--dir", default=DEFAULT_TEST_DIR, help="Folder berisi frame uji (default: frame_uji)")
    parser.add_argument("--imgsz", type=int, default=640, help="Ukuran gambar inferensi (default: 640)")
    parser.add_argument("--models", nargs="+", default=["yolov8n.pt", "yolov8s.pt"], help="Daftar model yang dibandingkan")
    parser.add_argument("--confs", nargs="+", type=float, default=[0.45, 0.55, 0.65, 0.75], help="Nilai confidence yang diuji")
    parser.add_argument("--include-pose", action="store_true", help="Ikut uji yolov8n-pose.pt (syarat titik tubuh)")
    args = parser.parse_args()

    imgs = kumpulkan_gambar_uji(args.dir)
    if not imgs:
        print(f"[INFO] Belum ada frame uji di folder: {args.dir}")
        print("Ambil minimal 3 frame uji dengan menjalankan monitor_yolo_pir.py lalu tekan tombol [u]:")
        print("  1) motor parkir (tanpa orang)")
        print("  2) orang berjalan")
        print("  3) pengendara motor")
        print("Setelah frame tersimpan di frame_uji/, jalankan lagi: python benchmark_kendaraan.py")
        return

    all_rows = []
    for m in args.models:
        print(f"[UJI] Menjalankan {m} pada {len(imgs)} frame (imgsz={args.imgsz}, agnostic_nms=True)...")
        all_rows.extend(evaluasi_model_pada_gambar(m, imgs, args.confs, args.imgsz, is_pose=False))

    if args.include_pose:
        print(f"[UJI] Menjalankan yolov8n-pose.pt (min 5 keypoints >= 0.40)...")
        all_rows.extend(evaluasi_model_pada_gambar("yolov8n-pose.pt", imgs, args.confs, args.imgsz, is_pose=True))

    print("\n| Model | Gambar | Conf | Person | Skor Person | Kendaraan | Waktu (ms) | FPS |")
    print("|---|---|---:|---:|---|---|---:|---:|")
    for r in all_rows:
        ps = ", ".join(r["person_scores"]) if r["person_scores"] else "-"
        vs = ", ".join(r["vehicles"]) if r["vehicles"] else "-"
        print(f"| {r['model']} | {r['img']} | {r['conf']:.2f} | {r['person_n']} | {ps} | {vs} | {r['avg_ms']:.1f} | {r['fps']:.1f} |")


if __name__ == "__main__":
    main()
