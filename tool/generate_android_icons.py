from pathlib import Path
from PIL import Image, ImageEnhance, ImageFile

# تتجاوز بيانات الصورة المرجعية التالفة جزئياً مع إعادة حفظ الأصول الناتجة بصورة سليمة.
ImageFile.LOAD_TRUNCATED_IMAGES = True
import shutil

# يجهّز أصول شاشة البداية وأيقونات Android من الصورة المرجعية.
ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets" / "images" / "brand_reference.jpg"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"
SPLASH_ASSET = ROOT / "assets" / "images" / "app_splash.jpg"

image = Image.open(SOURCE).convert("RGB")
width, height = image.size

# قصّ رأسي بنسبة شاشة الهاتف مع إبقاء السلة في المنتصف.
target_width = round(height * 9 / 19.5)
left = max(0, (width - target_width) // 2)
portrait = image.crop((left, 0, left + target_width, height))
portrait = ImageEnhance.Color(portrait).enhance(1.04)
portrait.resize((540, 1170), Image.Resampling.LANCZOS).save(
    SPLASH_ASSET, quality=88, optimize=True
)

# قصّ السلة نفسها بحواف ضيقة حتى تكون واضحة داخل أيقونة التطبيق.
side = min(width, height)
icon_left = (width - side) // 2
icon_top = (height - side) // 2
square = image.crop((icon_left, icon_top, icon_left + side, icon_top + side))
# يقرّب القص من السلة مع الإبقاء على هامش بسيط حولها.
crop_size = round(side * 0.52)
cx, cy = width / 2, height / 2
basket = image.crop((
    round(cx - crop_size / 2),
    round(cy - crop_size / 2),
    round(cx + crop_size / 2),
    round(cy + crop_size / 2),
))
basket = ImageEnhance.Contrast(basket).enhance(1.05)
basket = ImageEnhance.Color(basket).enhance(1.08)

# أيقونات الإصدارات القديمة بأحجام كثافة الشاشة المختلفة.
for density, size in {
    "mdpi": 48, "hdpi": 72, "xhdpi": 96,
    "xxhdpi": 144, "xxxhdpi": 192,
}.items():
    folder = ANDROID_RES / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    canvas = Image.new("RGB", (size, size), (100, 34, 12))
    artwork = basket.resize((round(size * 0.9), round(size * 0.9)), Image.Resampling.LANCZOS)
    canvas.paste(artwork, ((size - artwork.width) // 2, (size - artwork.height) // 2))
    canvas.save(folder / "ic_launcher.png", optimize=True)

# مقدمة الأيقونة التكيفية؛ تبقى السلة داخل المساحة الآمنة لقناع Android.
foreground_dir = ANDROID_RES / "drawable-nodpi"
foreground_dir.mkdir(parents=True, exist_ok=True)
foreground = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
artwork = basket.resize((280, 280), Image.Resampling.LANCZOS).convert("RGBA")
foreground.alpha_composite(artwork, ((432 - 280) // 2, (432 - 280) // 2))
foreground.save(foreground_dir / "ic_launcher_foreground.png", optimize=True)

# صورة الإقلاع الأصلية قبل ظهور واجهة Flutter.
shutil.copyfile(SPLASH_ASSET, foreground_dir / "launch_splash.jpg")
