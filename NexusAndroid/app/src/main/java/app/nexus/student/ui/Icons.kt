package app.nexus.student.ui

import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

/** One set of line icons, drawn for Nexus on a square of 24. The Windows app draws the same paths (NexusWindows/Nexus/Ui/Icons.cs). */
enum class Ic(val d: String, val filled: Boolean = false) {
    Down("M5 9l7 7l7-7"),
    Up("M5 15l7-7l7 7"),
    Chart("M5 20V13M12 20V5M19 20V9"),
    Grid("M5 5h5.500v5.500H5zM13.500 5H19v5.500h-5.500zM5 13.500h5.500V19H5zM13.500 13.500H19V19h-5.500z"),
    Rows("M5 6.500h14M5 12h14M5 17.500h14"),
    SmallGrid("M4.500 7h15v10h-15zM10 7v10"),
    Words("M5 7V5h14v2M12 5v14M9 19h6"),
    Picture("M5 5h14a1 1 0 0 1 1 1v12a1 1 0 0 1 -1 1H5a1 1 0 0 1 -1 -1V6a1 1 0 0 1 1 -1zM4.500 16l4.500-4.500l4 4l2.500-2.500l4 4M15.500 9h.01"),
    Spark("M12 4l1.800 5.200L19 11l-5.200 1.800L12 18l-1.800-5.200L5 11l5.200-1.800z"),
    Compare("M4 8h11v11H4zM9 8V5h11v11h-5"),
    Shuffle("M4 7h3c5 0 5 10 10 10h3M17 14l3 3l-3 3M4 17h3c1.800 0 3-1.200 4-2.800M13 9.800C14 8.200 15.200 7 17 7h3M17 4l3 3l-3 3"),
    Grip("M5 9h14M5 15h14"),
    Side("M5 5h14a1 1 0 0 1 1 1v12a1 1 0 0 1 -1 1H5a1 1 0 0 1 -1 -1V6a1 1 0 0 1 1 -1zM9.500 5v14"),
    Drop("M12 3.500c3.500 4 5.500 6.800 5.500 9.700a5.500 5.500 0 0 1 -11 0c0-2.900 2-5.700 5.500-9.700z"),
    Today("M4 7h16M4 12h9M4 17h6M18 17m-3 0a3 3 0 1 0 6 0a3 3 0 1 0 -6 0"),
    Tasks("M4 6l1.5 1.5L8.5 4.5M4 13l1.5 1.5L8.5 11.5M4 20l1.5 1.5L8.5 18.5M12 6h8M12 13h8M12 20h8"),
    Calendar("M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1 -1 1H5a1 1 0 0 1 -1 -1V6a1 1 0 0 1 1 -1zM4 10h16M8 3v4M16 3v4"),
    Courses("M4 5.5c3-1.5 6-1 8 .8c2-1.8 5-2.3 8-.8v13c-3-1.5-6-1-8 .8c-2-1.8-5-2.3-8-.8zM12 6.3v13"),
    Look("M12 3a9 9 0 1 0 0 18c1.6 0 2-1.1 1.5-2.2c-.7-1.6.3-2.8 1.8-2.8H18a3 3 0 0 0 3-3.2C20.600 7 16.700 3 12 3zM7.500 12h.01M9.500 7.800h.01M14.500 7.600h.01"),
    Settings("M4 7h10M18 7h2M4 17h2M10 17h10M16 7m-2 0a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M8 17m-2 0a2 2 0 1 0 4 0a2 2 0 1 0 -4 0"),
    Search("M11 11m-6.500 0a6.500 6.500 0 1 0 13 0a6.500 6.500 0 1 0 -13 0M16 16l4.500 4.500"),
    Plus("M12 5v14M5 12h14"),
    Close("M6 6l12 12M18 6L6 18"),
    Back("M15 5l-7 7l7 7"),
    Undo("M5 9h9.5a4.75 4.75 0 0 1 0 9.5H9M5 9l4-4M5 9l4 4"), Redo("M19 9H9.500a4.750 4.750 0 0 0 0 9.500H15M19 9l-4-4M19 9l-4 4"),
    Next("M9 5l7 7l-7 7"),
    More("M12 5.500h.01M12 12h.01M12 18.500h.01"),
    Check("M5 12.500l4.500 4.500L19 7.500"),
    Star("M12 3.800l2.500 5.200l5.700.8l-4.100 4l1 5.600l-5.100-2.700l-5.100 2.700l1-5.600l-4.100-4l5.700-.8z"),
    Starred("M12 3.800l2.500 5.200l5.700.8l-4.100 4l1 5.600l-5.100-2.700l-5.100 2.700l1-5.600l-4.100-4l5.700-.8z", true),
    File("M7 3h7l5 5v12a1 1 0 0 1 -1 1H7a1 1 0 0 1 -1 -1V4a1 1 0 0 1 1 -1zM14 3v5h5"),
    Folder("M3.500 6.500a1 1 0 0 1 1-1h4.500l2 2.500h8.500a1 1 0 0 1 1 1v9a1 1 0 0 1 -1 1h-15a1 1 0 0 1 -1 -1z"),
    Link("M10 14l5-5M8.500 11.500l-2.300 2.300a3.500 3.500 0 0 0 5 5l2.300-2.300M15.500 12.500l2.300-2.300a3.500 3.500 0 0 0 -5-5l-2.300 2.300"),
    Open("M13 5h6v6M19 5l-9 9M17 14v4a1 1 0 0 1 -1 1H6a1 1 0 0 1 -1 -1V8a1 1 0 0 1 1 -1h4"),
    Trash("M5 7h14M10 4h4M7 7l1 12a1 1 0 0 0 1 1h6a1 1 0 0 0 1 -1l1-12"),
    Edit("M5 19l1-4L16.500 4.500l3 3L9 18z"),
    Repeat("M5 11a5 5 0 0 1 5-5h8M15 3l3 3l-3 3M19 13a5 5 0 0 1 -5 5H6M9 21l-3-3l3-3"),
    Clock("M12 12m-8.500 0a8.500 8.500 0 1 0 17 0a8.500 8.500 0 1 0 -17 0M12 7v5l3.500 2"),
    Devices("M4 5h11a1 1 0 0 1 1 1v2M4 5a1 1 0 0 0 -1 1v8a1 1 0 0 0 1 1h7M8 19h3M15 10h5a1 1 0 0 1 1 1v8a1 1 0 0 1 -1 1h-5a1 1 0 0 1 -1 -1v-8a1 1 0 0 1 1 -1z"),
    Bell("M6 16V11a6 6 0 0 1 12 0v5l1.500 2h-15zM10 21h4"),
    Person("M12 8m-4 0a4 4 0 1 0 8 0a4 4 0 1 0 -8 0M4.500 20c1-4 4-5.500 7.500-5.500s6.500 1.500 7.500 5.500"),
    School("M3 9.500L12 5l9 4.500L12 14zM7 11.800V16c1.500 1.300 3.200 2 5 2s3.500-.7 5-2v-4.200M21 9.500V15"),
    Lock("M7 11h10a1 1 0 0 1 1 1v7a1 1 0 0 1 -1 1H7a1 1 0 0 1 -1 -1v-7a1 1 0 0 1 1 -1zM8.500 11V8a3.500 3.500 0 0 1 7 0v3"),
    Talk("M5 5h14a1 1 0 0 1 1 1v9a1 1 0 0 1 -1 1h-7l-4.500 4V16H5a1 1 0 0 1 -1 -1V6a1 1 0 0 1 1 -1z"),
    Mail("M4 6h16a1 1 0 0 1 1 1v10a1 1 0 0 1 -1 1H4a1 1 0 0 1 -1 -1V7a1 1 0 0 1 1 -1zM3.500 7l8.500 6.500L20.500 7"),
    Play("M8 5.500l10.500 6.500L8 18.500z"),
    Pause("M9 6v12M15 6v12"),
    Bug("M12 8a4 4 0 0 1 4 4v3a4 4 0 0 1 -8 0v-3a4 4 0 0 1 4-4zM9.500 8.500L8 6M14.500 8.500L16 6M8 13H4M20 13h-4M8 16.500L5 19M16 16.500L19 19"),
    Shield("M12 3l7.500 3v5.500c0 4.500-3 8-7.500 9.500c-4.500-1.500-7.500-5-7.500-9.500V6z");

    val image: ImageVector by lazy {
        ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).addPath(PathParser().parsePathString(d).toNodes(), fill = if (filled) SolidColor(Color.Black) else null, stroke = SolidColor(Color.Black),
            strokeLineWidth = if (this == More || this == Look) 2.1f else 1.7f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round).build()
    }
}
@Composable fun Ico(i: Ic, label: String?, modifier: Modifier = Modifier, tint: Color = LocalLook.current.ink) = Icon(i.image, label, modifier, tint)
