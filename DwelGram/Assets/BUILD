load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_group")

apple_resource_group(
    name = "MotionResources",
    resources = glob(["*.png","*.apng","DwelEmoji.txt","GiftMedia/*.png"]),
    structured_resources = glob(["Animations/*.json","Animations/*.scene"], allow_empty = True),
    visibility = ["//Telegram:__pkg__"],
)
