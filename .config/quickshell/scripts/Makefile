CXX ?= g++
CXXFLAGS ?= -O2 -std=c++17 -fPIC
INCLUDES ?= -I/usr/include/qt6 -I/usr/include/qt6/QtCore -I/usr/include/KF6/KHolidays
LIBS ?= -lQt6Core -lKF6Holidays
OPENCV_INC ?= -I/usr/include/opencv5
OPENCV_LIBS ?= -lopencv_core -lopencv_geometry -lopencv_imgproc -lopencv_imgcodecs -ldl

all: calendar-holidays wallpaper-fx-gen

calendar-holidays: calendar-holidays.cpp
	$(CXX) $(CXXFLAGS) $(INCLUDES) calendar-holidays.cpp -o calendar-holidays $(LIBS)

wallpaper-fx-gen: wallpaper-fx-gen.cpp
	$(CXX) $(CXXFLAGS) $(OPENCV_INC) wallpaper-fx-gen.cpp -o wallpaper-fx-gen $(OPENCV_LIBS)

clean:
	rm -f calendar-holidays wallpaper-fx-gen
