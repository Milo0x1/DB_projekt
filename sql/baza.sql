CREATE EXTENSION IF NOT EXISTS btree_gist;

DROP SCHEMA IF EXISTS projekt CASCADE;
CREATE SCHEMA projekt;
SET search_path TO projekt;

CREATE TABLE statusy_zadan (
    id_statusu  serial PRIMARY KEY,
    nazwa       varchar(20) NOT NULL UNIQUE
);

CREATE TABLE statusy_wezlow (
    id_statusu  serial PRIMARY KEY,
    nazwa       varchar(20) NOT NULL UNIQUE
);

CREATE TABLE typy_wezlow (
    id_typu     serial PRIMARY KEY,
    nazwa       varchar(20) NOT NULL UNIQUE
);

CREATE TABLE typy_zaleznosci (
    id_typu_zaleznosci serial PRIMARY KEY,
    nazwa       varchar(20) NOT NULL UNIQUE,
    opis        text
);

CREATE TABLE uzytkownicy (
    id_uzytkownika   serial PRIMARY KEY,
    login            varchar(32)  NOT NULL UNIQUE
                     CHECK (login ~ '^[a-z][a-z0-9_]{2,31}$'),
    imie             varchar(50)  NOT NULL,
    nazwisko         varchar(80)  NOT NULL,
    email            varchar(120) NOT NULL UNIQUE
                     CHECK (email ~* '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
    data_rejestracji date    NOT NULL DEFAULT current_date,
    aktywny          boolean NOT NULL DEFAULT true
);

CREATE TABLE grupy_obliczeniowe (
    id_grupy                 serial PRIMARY KEY,
    nazwa                    varchar(60) NOT NULL UNIQUE,
    opis                     text,
    limit_godzin_cpu         numeric(12,2) NOT NULL CHECK (limit_godzin_cpu > 0),
    wykorzystane_godziny_cpu numeric(12,2) NOT NULL DEFAULT 0 CHECK (wykorzystane_godziny_cpu >= 0),
    data_waznosci            date NOT NULL
);

CREATE TABLE wezly (
    id_wezla      serial PRIMARY KEY,
    nazwa         varchar(40) NOT NULL UNIQUE,
    id_typu       int NOT NULL REFERENCES typy_wezlow(id_typu),
    liczba_rdzeni int NOT NULL CHECK (liczba_rdzeni > 0),
    pamiec_gb     int NOT NULL CHECK (pamiec_gb > 0),
    liczba_gpu    int NOT NULL DEFAULT 0 CHECK (liczba_gpu >= 0),
    id_statusu    int NOT NULL REFERENCES statusy_wezlow(id_statusu),
    adres_ip      inet NOT NULL UNIQUE
);

CREATE TABLE partycje (
    id_partycji               serial PRIMARY KEY,
    nazwa                     varchar(40) NOT NULL UNIQUE,
    max_czas_min              int NOT NULL CHECK (max_czas_min > 0),
    max_rdzeni_na_zadanie     int NOT NULL CHECK (max_rdzeni_na_zadanie > 0),
    max_pamieci_gb_na_zadanie int NOT NULL CHECK (max_pamieci_gb_na_zadanie > 0),
    max_gpu_na_zadanie        int NOT NULL DEFAULT 0 CHECK (max_gpu_na_zadanie >= 0),
    priorytet                 int NOT NULL DEFAULT 0
);

CREATE TABLE zadania (
    id_zadania        serial PRIMARY KEY,
    nazwa             varchar(80) NOT NULL,
    id_uzytkownika    int NOT NULL REFERENCES uzytkownicy(id_uzytkownika),
    id_grupy          int NOT NULL REFERENCES grupy_obliczeniowe(id_grupy),
    id_partycji       int NOT NULL REFERENCES partycje(id_partycji),
    polecenie         text NOT NULL,
    zadane_rdzenie    int NOT NULL CHECK (zadane_rdzenie > 0),
    zadana_pamiec_gb  int NOT NULL CHECK (zadana_pamiec_gb > 0),
    zadane_gpu        int NOT NULL DEFAULT 0 CHECK (zadane_gpu >= 0),
    limit_czasu_min   int NOT NULL CHECK (limit_czasu_min > 0),
    id_statusu        int NOT NULL REFERENCES statusy_zadan(id_statusu),
    czas_zgloszenia   timestamptz NOT NULL DEFAULT now(),
    czas_startu       timestamptz,
    czas_zakonczenia  timestamptz,
    kod_wyjscia       int,
    CHECK (czas_startu IS NULL OR czas_startu >= czas_zgloszenia),
    CHECK (czas_zakonczenia IS NULL OR czas_zakonczenia >= COALESCE(czas_startu, czas_zgloszenia)),
    CHECK (kod_wyjscia IS NULL OR czas_zakonczenia IS NOT NULL)
);

CREATE TABLE rezerwacje (
    id_rezerwacji serial PRIMARY KEY,
    id_wezla      int NOT NULL REFERENCES wezly(id_wezla),
    id_grupy      int NOT NULL REFERENCES grupy_obliczeniowe(id_grupy),
    okres         tstzrange NOT NULL CHECK (NOT isempty(okres)),
    opis          text,
    id_tworzacego int NOT NULL REFERENCES uzytkownicy(id_uzytkownika),
    EXCLUDE USING gist (id_wezla WITH =, okres WITH &&)
);

CREATE TABLE okna_serwisowe (
    id_okna  serial PRIMARY KEY,
    id_wezla int NOT NULL REFERENCES wezly(id_wezla),
    okres    tstzrange NOT NULL CHECK (NOT isempty(okres)),
    opis     text,
    EXCLUDE USING gist (id_wezla WITH =, okres WITH &&)
);

CREATE TABLE awarie (
    id_awarii        serial PRIMARY KEY,
    id_wezla         int NOT NULL REFERENCES wezly(id_wezla),
    czas_wystapienia timestamptz NOT NULL DEFAULT now(),
    czas_usuniecia   timestamptz CHECK (czas_usuniecia IS NULL OR czas_usuniecia >= czas_wystapienia),
    opis             text NOT NULL,
    id_zglaszajacego int NOT NULL REFERENCES uzytkownicy(id_uzytkownika)
);
CREATE UNIQUE INDEX uq_awarie_otwarta ON awarie(id_wezla) WHERE czas_usuniecia IS NULL;

CREATE TABLE czlonkostwa (
    id_uzytkownika  int NOT NULL REFERENCES uzytkownicy(id_uzytkownika) ON DELETE CASCADE,
    id_grupy        int NOT NULL REFERENCES grupy_obliczeniowe(id_grupy) ON DELETE CASCADE,
    rola_w_grupie   varchar(10) NOT NULL DEFAULT 'członek'
                    CHECK (rola_w_grupie IN ('członek', 'kierownik')),
    data_dolaczenia date NOT NULL DEFAULT current_date,
    PRIMARY KEY (id_uzytkownika, id_grupy)
);

CREATE TABLE partycje_wezly (
    id_partycji int NOT NULL REFERENCES partycje(id_partycji) ON DELETE CASCADE,
    id_wezla    int NOT NULL REFERENCES wezly(id_wezla) ON DELETE CASCADE,
    PRIMARY KEY (id_partycji, id_wezla)
);

CREATE TABLE przydzialy (
    id_zadania             int NOT NULL REFERENCES zadania(id_zadania),
    id_wezla               int NOT NULL REFERENCES wezly(id_wezla),
    przydzielone_rdzenie   int NOT NULL CHECK (przydzielone_rdzenie > 0),
    przydzielona_pamiec_gb int NOT NULL CHECK (przydzielona_pamiec_gb > 0),
    przydzielone_gpu       int NOT NULL DEFAULT 0 CHECK (przydzielone_gpu >= 0),
    czas_przydzialu        timestamptz NOT NULL DEFAULT now(),
    czas_zwolnienia        timestamptz CHECK (czas_zwolnienia IS NULL OR czas_zwolnienia >= czas_przydzialu),
    PRIMARY KEY (id_zadania, id_wezla)
);

CREATE TABLE zaleznosci_zadan (
    id_zadania                 int NOT NULL REFERENCES zadania(id_zadania) ON DELETE CASCADE,
    id_zadania_poprzedzajacego int NOT NULL REFERENCES zadania(id_zadania) ON DELETE CASCADE,
    id_typu_zaleznosci         int NOT NULL REFERENCES typy_zaleznosci(id_typu_zaleznosci),
    PRIMARY KEY (id_zadania, id_zadania_poprzedzajacego),
    CHECK (id_zadania <> id_zadania_poprzedzajacego)
);
