"""Tells whether this computer is ready to train: the graphics card, the way out to the browser, and how fast it would go.

    python check_torch.py gpu | export | speed
"""

import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
import torch
from torch import nn
from torchvision.models import MobileNet_V3_Large_Weights, mobilenet_v3_large

from cards import CODES

SIZE = (768, 1024)


class Probe(nn.Module):
    """As heavy as the real network will be, and nothing more: the backbone with a map for each card at an eighth of the picture."""

    def __init__(self, weights=None):
        super().__init__()
        self.body = mobilenet_v3_large(weights=weights).features[:13]
        self.head = nn.Sequential(nn.Conv2d(112, 128, 1), nn.ReLU(), nn.Upsample(scale_factor=2, mode='nearest'), nn.Conv2d(128, 52, 3, padding=1))

    def forward(self, picture):
        return self.head(self.body(picture))


def gpu() -> None:
    print('PyTorch', torch.__version__, '| CUDA', torch.version.cuda, '|', torch.cuda.get_device_name(0))
    a = torch.randn(2000, 2000)
    apart = (a.cuda() @ a.cuda()).cpu().sub(a @ a).abs().max().item()
    print(f'mnożenie macierzy na karcie i na procesorze różni się najwyżej o {apart:.4f}')
    assert apart < 0.05


def export() -> None:
    import onnxruntime

    model = Probe(MobileNet_V3_Large_Weights.IMAGENET1K_V2).eval()
    picture = torch.rand(1, 3, *SIZE)
    with tempfile.TemporaryDirectory() as folder, torch.no_grad():
        path = Path(folder) / 'probe.onnx'
        torch.onnx.export(model, (picture,), str(path), input_names=['picture'], output_names=['cards'], dynamo=True, external_data=False)
        size = path.stat().st_size / 1e6
        session = onnxruntime.InferenceSession(path.read_bytes(), providers=['CPUExecutionProvider'])
        start = time.perf_counter()
        found = session.run(None, {'picture': picture.numpy()})[0]
        took = time.perf_counter() - start
        apart = np.abs(found - model(picture).numpy()).max()
    print(f'ONNX: {size:.1f} MB, wynik {found.shape}, na procesorze {took * 1000:.0f} ms, różnica wobec PyTorcha {apart:.5f}')
    assert found.shape[1] == len(CODES) and apart < 0.01


def make(seed: int) -> np.ndarray:
    from fans import photograph
    return photograph(seed, SIZE)[0]


def speed() -> None:
    model = Probe().cuda().train()
    optimizer = torch.optim.AdamW(model.parameters())
    pictures = torch.rand(16, 3, *SIZE, device='cuda')
    for step in range(40):
        if step == 10:
            torch.cuda.synchronize()
            start = time.perf_counter()
        optimizer.zero_grad()
        with torch.autocast('cuda', torch.bfloat16):
            loss = nn.functional.binary_cross_entropy_with_logits(model(pictures), torch.zeros(1, device='cuda').expand(16, 52, SIZE[0] // 8, SIZE[1] // 8))
        loss.backward()
        optimizer.step()
    torch.cuda.synchronize()
    print(f'karta uczy się na {30 * 16 / (time.perf_counter() - start):.0f} zdjęciach na sekundę, pamięć {torch.cuda.max_memory_allocated() / 1e9:.1f} GB')

    with ProcessPoolExecutor(16) as pool:
        list(pool.map(make, range(160)))
        start = time.perf_counter()
        for _ in pool.map(make, range(1000, 1960), chunksize=4):
            pass
        print(f'generator nadąża z {960 / (time.perf_counter() - start):.0f} zdjęciami na sekundę (16 procesów)')


if __name__ == '__main__':
    {'gpu': gpu, 'export': export, 'speed': speed}[sys.argv[1]]()
