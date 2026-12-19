"""Export the fork's vector icons for the standalone iPhone preview."""
from pathlib import Path
import subprocess
import shutil
root = Path("submodules/TelegramUI/Images.xcassets")
dest = Path("DwelGram/Assets")
for key in "Profile Stars Cake ChangePhone Channel Brush Chatbot Phone Appearance SavedMessages Link Gift Devices Data Settings Sticker Messages Group".split():
    folder = root / "Item List/Icons" / (key+".imageset")
    subprocess.run(["pdftocairo","-png","-singlefile","-transp","-scale-to","90",*folder.glob("*.pdf"),dest/("DG"+key)],check=True)
for key in ["IconAttachment","IconMicrophone","AccessoryIconStickers"]:
    folder = root / "Chat/Input/Text" / (key+".imageset")
    shutil.copyfile(next(folder.glob("*@3x.png")), dest/("DG"+key+".png"))
