from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFile
import shutil

# يحافظ على صورة الإقلاع المرجعية ويولّد أيقونة متجر واضحة بألوان مستقلة عن الصورة.
ImageFile.LOAD_TRUNCATED_IMAGES = True

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets" / "images" / "brand_reference.jpg"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"
SPLASH_ASSET = ROOT / "assets" / "images" / "app_splash.jpg"

# إنشاء صورة الإقلاع الرأسية من الصورة المرجعية دون تغيير أصلها.
image = Image.open(SOURCE).convert("RGB")
width, height = image.size
target_width = round(height * 9 / 19.5)
left = max(0, (width - target_width) // 2)
portrait = image.crop((left, 0, left + target_width, height))
portrait = ImageEnhance.Color(portrait).enhance(1.04)
portrait.resize((540, 1170), Image.Resampling.LANCZOS).save(
    SPLASH_ASSET, quality=90, optimize=True
)

# يرسم سلة خضار وفواكه بألوان متباينة لتظل تفاصيل الأيقونة واضحة على خلفيات Android.
def create_icon_art(size):
    scale = 3
    canvas_size = size * scale
    art = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(art)
    s = scale

    # ظلال خفيفة أسفل السلة لإعطاء عمق بصري.
    draw.ellipse((92*s, 340*s, 340*s, 382*s), fill=(4, 38, 27, 90))

    # أوراق الخضار الخلفية.
    draw.ellipse((105*s, 95*s, 215*s, 250*s), fill=(72, 158, 76, 255))
    draw.ellipse((190*s, 72*s, 300*s, 235*s), fill=(113, 184, 76, 255))
    draw.ellipse((245*s, 118*s, 350*s, 258*s), fill=(45, 135, 68, 255))
    draw.line((155*s, 218*s, 170*s, 110*s), fill=(28, 100, 54, 255), width=7*s)
    draw.line((240*s, 214*s, 250*s, 92*s), fill=(44, 112, 54, 255), width=7*s)
    draw.line((286*s, 225*s, 310*s, 142*s), fill=(24, 91, 48, 255), width=7*s)

    # ثمار واضحة بأحجام مختلفة.
    draw.ellipse((112*s, 164*s, 218*s, 272*s), fill=(224, 72, 53, 255))
    draw.ellipse((184*s, 132*s, 284*s, 238*s), fill=(246, 177, 54, 255))
    draw.ellipse((253*s, 173*s, 350*s, 270*s), fill=(115, 177, 61, 255))
    draw.ellipse((152*s, 116*s, 222*s, 190*s), fill=(240, 91, 54, 255))
    draw.ellipse((215*s, 202*s, 284*s, 270*s), fill=(210, 58, 47, 255))

    # لمعات صغيرة تعطي الثمار مظهراً مصقولاً.
    draw.ellipse((132*s, 184*s, 151*s, 203*s), fill=(255, 190, 156, 190))
    draw.ellipse((204*s, 150*s, 222*s, 168*s), fill=(255, 232, 168, 210))
    draw.ellipse((273*s, 188*s, 291*s, 206*s), fill=(206, 232, 150, 200))

    # مقبض السلة.
    draw.arc((115*s, 178*s, 325*s, 360*s), start=180, end=360,
             fill=(255, 224, 169, 255), width=17*s)

    # جسم السلة بحد خارجي سميك وحواف سفلية مستديرة.
    basket = [(88*s, 232*s), (344*s, 232*s), (309*s, 352*s), (123*s, 352*s)]
    draw.polygon(basket, fill=(191, 112, 48, 255))
    draw.line(basket + [basket[0]], fill=(255, 222, 165, 255), width=13*s, joint="curve")
    draw.line((105*s, 260*s, 327*s, 260*s), fill=(255, 213, 150, 255), width=8*s)
    draw.line((139*s, 276*s, 151*s, 340*s), fill=(121, 68, 34, 255), width=8*s)
    draw.line((197*s, 276*s, 202*s, 344*s), fill=(121, 68, 34, 255), width=8*s)
    draw.line((255*s, 276*s, 245*s, 344*s), fill=(121, 68, 34, 255), width=8*s)
    draw.line((314*s, 276*s, 297*s, 340*s), fill=(121, 68, 34, 255), width=8*s)

    # شريط أمامي فاتح يحدد شكل السلة على الخلفية الداكنة.
    draw.rounded_rectangle((92*s, 229*s, 340*s, 263*s), radius=12*s,
                           fill=(225, 159, 83, 255),
                           outline=(255, 231, 185, 255), width=5*s)

    return art.resize((size, size), Image.Resampling.LANCZOS)

# خلفية متدرجة خضراء موحدة لأيقونات Android القديمة والتكيفية.
def create_background(size):
    background = Image.new("RGB", (size, size))
    pixels = background.load()
    for y in range(size):
        for x in range(size):
            glow = max(0.0, 1.0 - (((x-size*0.38)**2 + (y-size*0.30)**2) ** 0.5) / (size*0.95))
            pixels[x, y] = (
                int(12 + 13 * glow),
                int(68 + 40 * glow),
                int(48 + 18 * glow),
            )
    return background

for density, size in {
    "mdpi": 48, "hdpi": 72, "xhdpi": 96,
    "xxhdpi": 144, "xxxhdpi": 192,
}.items():
    folder = ANDROID_RES / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    background = create_background(size)
    artwork = create_icon_art(size)
    # يترك هامشاً آمناً حتى لا تقترب السلة من حدود قناع الأيقونة.
    inset = round(size * 0.12)
    artwork = artwork.resize((size - 2*inset, size - 2*inset), Image.Resampling.LANCZOS)
    background = background.convert("RGBA")
    background.alpha_composite(artwork, (inset, inset))
    background.convert("RGB").save(folder / "ic_launcher.png", optimize=True)

foreground_dir = ANDROID_RES / "drawable-nodpi"
foreground_dir.mkdir(parents=True, exist_ok=True)
create_icon_art(432).save(
    foreground_dir / "ic_launcher_foreground.png", optimize=True
)
shutil.copyfile(SPLASH_ASSET, foreground_dir / "launch_splash.jpg")
