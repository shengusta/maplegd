import unittest
from unittest.mock import Mock

from wz_converter.exporters.ui import (
    CHAT_BALLOON_IMAGE,
    chat_balloon_styles,
)
from wz_converter.wz import WzFileSystem, WzNode


class ChatBalloonStylesTest(unittest.TestCase):
    def test_discovers_all_numeric_character_styles(self):
        wz = Mock(spec=WzFileSystem)
        wz.has_image.return_value = True

        root = WzNode("ChatBalloon.img")

        for name in (
            "30", "npc", "2", "pet", "100",
            "0", "dead", "18", "other"
        ):
            root.add(WzNode(name))

        wz.image.return_value = root

        self.assertEqual(
            chat_balloon_styles(wz),
            ("npc", "dead", "pet/0",
             "0", "2", "18", "30", "100"),
        )

        wz.image.assert_called_once_with(CHAT_BALLOON_IMAGE)

    def test_missing_chat_balloon_image(self):
        wz = Mock(spec=WzFileSystem)
        wz.has_image.return_value = False

        self.assertEqual(chat_balloon_styles(wz), ())
        wz.image.assert_not_called()


if __name__ == "__main__":
    unittest.main()