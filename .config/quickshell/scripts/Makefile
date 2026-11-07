CXX ?= g++
CXXFLAGS ?= -O2 -std=c++17 -fPIC
INCLUDES ?= -I/usr/include/qt6 -I/usr/include/qt6/QtCore -I/usr/include/KF6/KHolidays
LIBS ?= -lQt6Core -lKF6Holidays

all: calendar-holidays

calendar-holidays: calendar-holidays.cpp
	$(CXX) $(CXXFLAGS) $(INCLUDES) calendar-holidays.cpp -o calendar-holidays $(LIBS)

clean:
	rm -f calendar-holidays
