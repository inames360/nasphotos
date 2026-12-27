package io.github.inames360.nasphotos;

import android.icu.text.Transliterator;
import android.icu.util.ULocale;

import java.util.Locale;

/** The module reports in English. This turns its known messages into Chinese when the phone is set to Chinese. */
final class Words {
    private static final String[][] ZH = {
        { "not on Wi-Fi", "没有连接 Wi-Fi" },
        { "phone too hot", "手机太热，凉一点再试" },
        { "battery only (\\d+%)", "电量只有 $1，请充电" },
        { "battery (\\d+%) and not charging", "电量 $1 且没有充电，请插上充电器" },
        { "module (\\S+) is missing or disabled", "模块 $1 没有启用" },
        { "Zygisk is off", "Magisk 里的 Zygisk 没有打开" },
        { "paused by hand", "手动暂停" },
        { "paused \\(STOP file\\)", "已暂停" },
        { "phone is in use", "手机正在使用" },
        { "wrong Google account in this space", "这个空间登录的 Google 帐户不对" },
        { "cannot read Google Photos", "读不到 Google 相册的数据" },
        { "(\\d+) earlier files are still uploading", "之前的 $1 张还在上传" },
        { "(\\d+) files continue uploading next time", "$1 张下次继续上传" },
        { "phone storage is low", "手机空间不足" },
        { "NAS not reachable", "连不上 NAS" },
        { "NAS stopped answering", "NAS 中途没有响应" },
        { "could not open space (\\d+)", "打不开空间 $1" },
        { "Google charged storage for new photos", "新照片占用了 Google 空间" },
        { "Google charged storage for (\\d+) new file\\(s\\)", "$1 张新照片占用了 Google 空间" },
        { "Phone is still in the other space", "手机还停在另一个空间" },
        { "Google account not confirmed yet \\(nasphotos trust \\S+\\)", "Google 帐户还没确认" },
        { "could not choose files", "选照片时出错" },
        { "cannot create the phone folder", "不能建立手机文件夹" },
        { "state database error", "记录文件出错" },
        { "another run is active", "已有一个备份在进行" },
        { "PROBLEM, ", "有问题，" },
        { "PROBLEM  ", "✗ " },
        { "(?m)^ok       ", "✓ " },
        { "(?m)^skipped  ", "– " },
        { "STOPPED\\. ", "已停止。" },
        { "(\\d+) photos, (\\d+) MB", "$1 张，$2 MB" },
        { "sqlite3 starts", "数据库工具正常" },
        { "rclone starts", "NAS 工具正常" },
        { "(?m)^(✓|✗) settings", "$1 设置" },
        { "phone state", "手机状态" },
        { "NAS login is stored", "NAS 登录已保存" },
        { "current space can be read", "能读取当前空间" },
        { "NAS folder can be read", "能读取 NAS 文件夹" },
        { "the confirmed Google account is signed in", "Google 帐户正确" },
        { "this version of Google Photos can be checked", "支持这个版本的 Google 相册" },
        { "space (\\d+) is not open; open it once and run doctor again", "空间 $1 还没打开，请打开一次再检查" },
        { "No problems found", "没有发现问题" },
        { "Fix the problems above first", "请先解决上面的问题" },
        { "(?m)^saved$", "已保存" },
        { "folder can be read", "能读取文件夹" },
        { "CANNOT read the folder", "读不到文件夹，请检查密码和权限" },
        { "could not store the password", "密码没有保存成功" },
        { "empty input, nothing saved", "内容为空，没有保存" },
        { "Limit: ", "上限：" },
    };

    static String local(String s) {
        if (!Locale.getDefault().getLanguage().equals("zh")) return s;
        for (String[] w : ZH) s = s.replaceAll(w[0], w[1]);
        return traditional() ? Transliterator.getInstance("Hans-Hant").transliterate(s) : s;
    }

    private static boolean traditional() {
        return ULocale.addLikelySubtags(ULocale.getDefault()).getScript().equals("Hant");
    }

    private Words() { }
}
