using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Cdb.Server.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddPriorityAndGenerator : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "Priority",
                table: "BidNodes",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<string>(
                name: "GeneratorJson",
                table: "BiddingSystems",
                type: "text",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "Priority",
                table: "BidNodes");

            migrationBuilder.DropColumn(
                name: "GeneratorJson",
                table: "BiddingSystems");
        }
    }
}
