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
for path in ["Chat List/PeerVerifiedIconBackground","Chat List/PeerVerifiedIconForeground","Chat List/ComposeIcon","Chat List/SearchIcon","Settings/QrButtonIcon","Settings/SetAvatar","Call List/CallIcon","Call List/NewCallListIcon"]:
    folder = root / (path+".imageset")
    subprocess.run(["pdftocairo","-png","-singlefile","-transp","-scale-to","90",*folder.glob("*.pdf"),dest/("DG"+path.split("/")[-1])],check=True)
for path in ["Chat/Input/Accessory Panels/ReplyIcon","Chat/Input/Text/SendIcon"]:
    folder = root / (path+".imageset")
    subprocess.run(["pdftocairo","-png","-singlefile","-transp","-scale-to","90",*folder.glob("*.pdf"),dest/("DG"+path.split("/")[-1])],check=True)
shutil.copyfile(next((root/"Chat List/PeerPinnedIcon.imageset").glob("*@3x.png")), dest/"DGPeerPinnedIcon.png")

# Preserve the aspect ratio and transparent padding of navigation and input glyphs.
glyphs = {
    **{"Nav"+name: "Navigation/"+name for name in
       ("Back", "Close", "Sort", "Search", "Done", "Add", "Share", "Info", "Disclosure")},
    **{name:"Contact List/"+name for name in
       ("AddMemberIcon", "CreateGroupActionIcon", "CreateChannelActionIcon")},
    **{name:"Chat/Input/Text/"+name for name in ("AccessoryIconGift", "AccessoryIconKeyboard")},
    **{name:"Chat List/"+name for name in
       ("CallOutgoingIcon", "CallIncomingIcon", "VoiceMessageIcon", "InfoIcon")},
    "ArchiveIcon":"Chat List/Search/Archive",
}
for key,path in glyphs.items():
    folder = root / (path+".imageset")
    output = dest / ("DG"+key)
    pdf = next(folder.glob("*.pdf"),None)
    if pdf:
        subprocess.run(["pdftocairo","-png","-singlefile","-transp","-scale-to","90",pdf,output],check=True)
    else:
        shutil.copyfile(next(folder.glob("*@3x.png")),output.with_suffix(".png"))
