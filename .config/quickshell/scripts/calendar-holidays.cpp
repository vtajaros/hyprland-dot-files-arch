#include <iostream>
#include <kholidays/holidayregion.h>
#include <kholidays/holiday.h>
#include <QDate>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QFile>
#include <QSaveFile>
#include <QDir>
#include <QFileInfo>
#include <algorithm>
#include <vector>

struct RegionInfo {
    QString code;
    QString name;
    QString countryCode;
    QString description;
};

int cmdRegions() {
    auto codes = KHolidays::HolidayRegion::regionCodes();
    std::vector<RegionInfo> regions;
    regions.reserve(codes.size());

    for (const auto &code : codes) {
        regions.push_back({
            code,
            KHolidays::HolidayRegion::name(code),
            KHolidays::HolidayRegion::countryCode(code),
            KHolidays::HolidayRegion::description(code)
        });
    }

    std::sort(regions.begin(), regions.end(), [](const RegionInfo &a, const RegionInfo &b) {
        if (a.name != b.name) return a.name < b.name;
        return a.code < b.code;
    });

    QJsonArray arr;
    for (const auto &r : regions) {
        QJsonObject obj;
        obj["code"] = r.code;
        obj["name"] = r.name;
        obj["countryCode"] = r.countryCode;
        obj["description"] = r.description;
        arr.append(obj);
    }

    QJsonDocument doc(arr);
    std::cout << doc.toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return 0;
}

int cmdGet(const QString &regionCode, int startYear, int endYear) {
    KHolidays::HolidayRegion region(regionCode);
    if (!region.isValid()) {
        std::cerr << "Invalid region code: " << regionCode.toStdString() << std::endl;
        return 1;
    }

    QJsonObject root;
    root["region"] = regionCode;
    root["name"] = region.name();

    QJsonObject daysObj;
    for (int y = startYear; y <= endYear; ++y) {
        auto holidays = region.rawHolidays(QDate(y, 1, 1), QDate(y, 12, 31));
        for (const auto &h : holidays) {
            QString key = h.observedStartDate().toString("yyyy-MM-dd");
            QJsonArray list = daysObj.value(key).toArray();
            QString hName = h.name().trimmed();
            bool exists = false;
            for (const auto &val : list) {
                if (val.toString() == hName) {
                    exists = true;
                    break;
                }
            }
            if (!exists) {
                list.append(hName);
            }
            daysObj[key] = list;
        }
    }

    root["days"] = daysObj;
    QJsonDocument doc(root);
    std::cout << doc.toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return 0;
}

QJsonObject loadJsonFile(const QString &path, bool *ok) {
    if (!QFile::exists(path)) {
        if (ok) *ok = true;
        return QJsonObject();
    }
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        if (ok) *ok = false;
        return QJsonObject();
    }
    QByteArray raw = file.readAll();
    if (raw.trimmed().isEmpty()) {
        if (ok) *ok = true;
        return QJsonObject();
    }
    QJsonParseError err;
    QJsonDocument doc = QJsonDocument::fromJson(raw, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        if (ok) *ok = false;
        return QJsonObject();
    }
    if (ok) *ok = true;
    return doc.object();
}

bool saveJsonFile(const QString &path, const QJsonObject &obj) {
    QFileInfo fi(path);
    QDir().mkpath(fi.dir().absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        return false;
    }
    const QByteArray bytes = QJsonDocument(obj).toJson(QJsonDocument::Indented);
    if (file.write(bytes) != bytes.size()) {
        return false;
    }
    return file.commit();
}

int cmdSync(const QString &regionCode, int startYear, int endYear, const QString &jsonPath, bool removeOldFirst) {
    KHolidays::HolidayRegion region(regionCode);
    if (!region.isValid()) {
        std::cerr << "Invalid region code: " << regionCode.toStdString() << std::endl;
        return 1;
    }

    bool loadOk = false;
    QJsonObject events = loadJsonFile(jsonPath, &loadOk);
    if (!loadOk) {
        std::cerr << "Failed to load existing calendar events json: " << jsonPath.toStdString() << std::endl;
        return 1;
    }
    int removedCount = 0;

    if (removeOldFirst) {
        QStringList keys = events.keys();
        for (const auto &k : keys) {
            QJsonArray list = events.value(k).toArray();
            QJsonArray filtered;
            for (const auto &item : list) {
                QString s = item.toString();
                if (s.startsWith("[Holiday] ") || s.startsWith("[Holiday]")) {
                    removedCount++;
                } else {
                    filtered.append(item);
                }
            }
            if (filtered.isEmpty()) {
                events.remove(k);
            } else {
                events[k] = filtered;
            }
        }
    }

    int addedCount = 0;
    for (int y = startYear; y <= endYear; ++y) {
        auto holidays = region.rawHolidays(QDate(y, 1, 1), QDate(y, 12, 31));
        for (const auto &h : holidays) {
            QString key = h.observedStartDate().toString("yyyy-MM-dd");
            QString remText = "[Holiday] " + h.name().trimmed();
            QJsonArray list = events.value(key).toArray();
            bool exists = false;
            for (const auto &item : list) {
                if (item.toString() == remText) {
                    exists = true;
                    break;
                }
            }
            if (!exists) {
                list.append(remText);
                addedCount++;
            }
            events[key] = list;
        }
    }

    if (!saveJsonFile(jsonPath, events)) {
        std::cerr << "Failed to save json: " << jsonPath.toStdString() << std::endl;
        return 1;
    }

    QJsonObject res;
    res["status"] = "ok";
    res["region"] = regionCode;
    res["regionName"] = region.name();
    res["startYear"] = startYear;
    res["endYear"] = endYear;
    res["added"] = addedCount;
    res["removed"] = removedCount;

    QJsonDocument doc(res);
    std::cout << doc.toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return 0;
}

int cmdRemove(const QString &jsonPath) {
    bool loadOk = false;
    QJsonObject events = loadJsonFile(jsonPath, &loadOk);
    if (!loadOk) {
        std::cerr << "Failed to load existing calendar events json: " << jsonPath.toStdString() << std::endl;
        return 1;
    }
    int removedCount = 0;
    QStringList keys = events.keys();
    for (const auto &k : keys) {
        QJsonArray list = events.value(k).toArray();
        QJsonArray filtered;
        for (const auto &item : list) {
            QString s = item.toString();
            if (s.startsWith("[Holiday] ") || s.startsWith("[Holiday]")) {
                removedCount++;
            } else {
                filtered.append(item);
            }
        }
        if (filtered.isEmpty()) {
            events.remove(k);
        } else {
            events[k] = filtered;
        }
    }

    if (!saveJsonFile(jsonPath, events)) {
        std::cerr << "Failed to save json: " << jsonPath.toStdString() << std::endl;
        return 1;
    }

    QJsonObject res;
    res["status"] = "ok";
    res["removed"] = removedCount;
    QJsonDocument doc(res);
    std::cout << doc.toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return 0;
}

bool parseYearArg(const char *arg, int &outYear) {
    bool ok = false;
    int y = QString::fromUtf8(arg).toInt(&ok);
    if (!ok || y < 1900 || y > 2200) {
        return false;
    }
    outYear = y;
    return true;
}

int main(int argc, char *argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: calendar-holidays <regions|get|add|sync|remove> [args...]" << std::endl;
        return 1;
    }

    QString cmd = QString::fromUtf8(argv[1]);

    if (cmd == "regions") {
        return cmdRegions();
    } else if (cmd == "get" && argc >= 4) {
        QString reg = QString::fromUtf8(argv[2]);
        int y1 = 0;
        int y2 = 0;
        if (!parseYearArg(argv[3], y1)) {
            std::cerr << "Invalid start year" << std::endl;
            return 1;
        }
        if (argc >= 5) {
            if (!parseYearArg(argv[4], y2)) {
                std::cerr << "Invalid end year" << std::endl;
                return 1;
            }
        } else {
            y2 = y1;
        }
        if (y1 > y2 || (y2 - y1) > 20) {
            std::cerr << "Invalid year range" << std::endl;
            return 1;
        }
        return cmdGet(reg, y1, y2);
    } else if ((cmd == "sync" || cmd == "add") && argc >= 6) {
        QString reg = QString::fromUtf8(argv[2]);
        int y1 = 0;
        int y2 = 0;
        if (!parseYearArg(argv[3], y1) || !parseYearArg(argv[4], y2) || y1 > y2 || (y2 - y1) > 20) {
            std::cerr << "Invalid year range" << std::endl;
            return 1;
        }
        QString path = QString::fromUtf8(argv[5]);
        bool removeOld = (cmd == "sync");
        return cmdSync(reg, y1, y2, path, removeOld);
    } else if (cmd == "remove" && argc >= 3) {
        QString path = QString::fromUtf8(argv[2]);
        return cmdRemove(path);
    }

    std::cerr << "Invalid arguments" << std::endl;
    return 1;
}
